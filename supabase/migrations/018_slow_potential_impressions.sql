-- 滞销潜力改为按近30天广告展示量分级：
-- 低潜力 <700；中潜力 700–1499；高潜力 >=1500。

update public.thresholds
set
  name = '滞销-B 低潜力',
  formula = '销量=0 且 近30天广告展示量<低潜边界 且 FBA可售>0',
  value = '700',
  unit = '次展示',
  note = '低潜力展示量上限',
  updated_at = now()
where id = 18;

update public.thresholds
set
  name = '滞销-C 中潜力',
  formula = '低潜边界≤近30天广告展示量<高潜边界 且 销量=0 且 FBA可售>0',
  value = '700 / 1500',
  unit = '次展示',
  note = '两个值分别为低潜边界和高潜边界',
  updated_at = now()
where id = 19;

update public.thresholds
set
  name = '滞销-D 高潜力',
  formula = '近30天广告展示量≥高潜边界 且 销量=0 且 FBA可售>0',
  value = '1500',
  unit = '次展示',
  note = '引用第19项第二个值',
  updated_at = now()
where id = 20;
