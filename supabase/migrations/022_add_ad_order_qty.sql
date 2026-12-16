-- 新增独立指标“广告订单量”（广告订单，与广告销量分开统计）。
-- 广告CVR（转化率）改为：广告订单量 ÷ 点击。

alter table public.products
  add column if not exists ad_order_qty integer not null default 0;

alter table public.weekly_metric_snapshots
  add column if not exists ad_order_qty numeric not null default 0;

-- 旧数据没有广告订单量，先用原广告销量回填，保证升级前后 CVR 口径连续；
-- 后续新导入会以模板中的“广告订单量”列为准。
update public.products
set ad_order_qty = ad_orders
where ad_order_qty = 0 and ad_orders > 0;

update public.weekly_metric_snapshots
set ad_order_qty = ad_orders
where ad_order_qty = 0 and ad_orders > 0;

-- 将原快照重建函数改名为 base，再由内部包装函数补齐 ad_order_qty。
do $$
begin
  if to_regprocedure('public.rebuild_weekly_metric_snapshots_base(bigint)') is null
     and to_regprocedure('public.rebuild_weekly_metric_snapshots_internal(bigint)') is not null then
    alter function public.rebuild_weekly_metric_snapshots_internal(bigint) rename to rebuild_weekly_metric_snapshots_base;
  end if;
end;
$$;

create or replace function public.rebuild_weekly_metric_snapshots_internal(p_batch_id bigint)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.rebuild_weekly_metric_snapshots_base(p_batch_id);

  update public.weekly_metric_snapshots s
  set ad_order_qty = agg.qty
  from (
    select
      coalesce(nullif(p.owner, ''), '未分配') as owner,
      coalesce(sum(p.ad_order_qty), 0) as qty
    from public.products p
    where p.batch_id = p_batch_id
    group by coalesce(nullif(p.owner, ''), '未分配')
  ) agg
  where s.batch_id = p_batch_id
    and s.owner = agg.owner;
end;
$$;

revoke all on function public.rebuild_weekly_metric_snapshots_internal(bigint) from public;
revoke all on function public.rebuild_weekly_metric_snapshots_internal(bigint) from anon;
revoke all on function public.rebuild_weekly_metric_snapshots_internal(bigint) from authenticated;

-- 阈值第 12 项：广告CVR预警的公式改为 广告订单量 ÷ 点击。
update public.thresholds
set formula = '广告订单量 ÷ 点击', updated_at = now()
where id = 12;

-- 重建当前批次汇总，确保广告订单量进入周快照。
do $$
declare
  v_batch_id bigint;
begin
  select id into v_batch_id
  from public.import_batches
  where is_current = true
  order by id desc
  limit 1;
  if v_batch_id is not null then
    perform public.rebuild_weekly_metric_snapshots_internal(v_batch_id);
  end if;
end;
$$;
