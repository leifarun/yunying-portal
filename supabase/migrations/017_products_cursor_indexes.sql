-- 商品明细改为按主键游标加载，补充匹配的复合索引，避免大批次深分页超时。
create index if not exists idx_products_batch_id_id
  on public.products (batch_id, id);

create index if not exists idx_products_batch_id_owner_id
  on public.products (batch_id, owner, id);

analyze public.products;
