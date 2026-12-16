-- 同一周（week_start + week_end）只保留一条导入批次。
-- 1) 清理历史重复批次：优先保留当前生效批次，其次保留已生效的最新批次；
-- 2) 重复导入时复用原批次覆盖更新，不再新增重复周次；
-- 3) 通过唯一索引防止同一周期出现多条已生效批次。

do $$
declare
  v_pair record;
  v_keep bigint;
  v_dup bigint;
begin
  -- SQL Editor 以数据库管理员身份执行时 auth.uid() 为空，
  -- 动作触发器的非管理员分支会把 batch_id 还原为旧值，因此迁移期间临时停用该触发器。
  execute 'alter table public.actions disable trigger trg_set_action_identity';

  for v_pair in
    select week_start, week_end
    from public.import_batches
    group by week_start, week_end
    having count(*) > 1
  loop
    select id into v_keep
    from public.import_batches
    where week_start = v_pair.week_start
      and week_end = v_pair.week_end
    order by is_current desc, (status = '已生效') desc, id desc
    limit 1;

    for v_dup in
      select id
      from public.import_batches
      where week_start = v_pair.week_start
        and week_end = v_pair.week_end
        and id <> v_keep
      order by id
    loop
      -- 处理记录仍归属这一周
      update public.actions set batch_id = v_keep where batch_id = v_dup;

      -- 保留原批次的任务分配，重复批次独有的分配并入
      insert into public.weekly_task_assignments
        (batch_id, week_no, week_start, week_end, owner, board_key, target_count, assigned_by, updated_at)
      select v_keep, week_no, week_start, week_end, owner, board_key, target_count, assigned_by, updated_at
      from public.weekly_task_assignments
      where batch_id = v_dup
      on conflict (batch_id, owner, board_key) do nothing;

      -- 看板快照：原批次已有的保留，缺失的从重复批次补入
      delete from public.weekly_metric_snapshots d
      where d.batch_id = v_dup
        and exists (
          select 1 from public.weekly_metric_snapshots k
          where k.batch_id = v_keep and k.owner = d.owner
        );
      update public.weekly_metric_snapshots set batch_id = v_keep where batch_id = v_dup;

      -- 删除重复批次（周统计、任务分配、快照随外键一并清理）
      delete from public.import_batches where id = v_dup;
    end loop;
  end loop;

  execute 'alter table public.actions enable trigger trg_set_action_identity';
end;
$$;

create unique index if not exists uq_import_batches_week_active
  on public.import_batches (week_start, week_end)
  where status = '已生效';

create or replace function public.activate_import_batch(p_batch_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_new public.import_batches%rowtype;
  v_keep_id bigint;
  v_result jsonb;
begin
  if not public.is_admin() then
    raise exception '只有主管可以导入数据';
  end if;

  select * into v_new from public.import_batches where id = p_batch_id;
  if v_new.id is null then
    raise exception '导入批次不存在';
  end if;

  select id into v_keep_id
  from public.import_batches
  where week_start = v_new.week_start
    and week_end = v_new.week_end
    and id <> p_batch_id
  order by is_current desc, (status = '已生效') desc, id desc
  limit 1;

  if v_keep_id is not null then
    -- 同一周期已有批次：把本次导入合并进原批次，保持周批次记录唯一
    delete from public.products where batch_id = v_keep_id;
    update public.products set batch_id = v_keep_id where batch_id = p_batch_id;

    update public.actions set batch_id = v_keep_id where batch_id = p_batch_id;

    insert into public.weekly_task_assignments
      (batch_id, week_no, week_start, week_end, owner, board_key, target_count, assigned_by, updated_at)
    select v_keep_id, week_no, week_start, week_end, owner, board_key, target_count, assigned_by, updated_at
    from public.weekly_task_assignments
    where batch_id = p_batch_id
    on conflict (batch_id, owner, board_key) do nothing;

    delete from public.weekly_metric_snapshots where batch_id = p_batch_id;
    delete from public.import_batches where id = p_batch_id;

    update public.import_batches
    set week_no = v_new.week_no,
        file_name = v_new.file_name,
        row_count = v_new.row_count,
        imported_by = v_new.imported_by,
        status = '导入中'
    where id = v_keep_id;

    p_batch_id := v_keep_id;
  end if;

  v_result := public.activate_import_batch_core(p_batch_id);
  perform public.rebuild_weekly_metric_snapshots_internal(p_batch_id);
  return v_result;
end;
$$;

grant execute on function public.activate_import_batch(bigint) to authenticated;
