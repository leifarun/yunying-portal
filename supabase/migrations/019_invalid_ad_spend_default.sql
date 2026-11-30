-- 广告无效花费默认门槛调整为广告花费 >10。
-- ACOS 继续引用第15项，当前默认值为20%。

update public.thresholds
set
  value = '10',
  formula = '广告花费>下限 且（ACOS>第15项 或 广告订单=0）',
  unit = '花费',
  note = '第26项为广告花费下限，ACOS引用第15项',
  updated_at = now()
where id = 26;
