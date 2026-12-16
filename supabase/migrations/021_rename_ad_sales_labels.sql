-- 指标显示文案统一：
-- 广告订单量 / 广告订单 / 广告订单占比 → 广告销量 / 广告销量占比。
-- 仅修改 thresholds 的展示文案，不修改任何阈值数值、单位或计算逻辑。

update public.thresholds
set
  name = case id
    when 3 then '广告销量目标占比'
    when 10 then '广告销量占比预警'
    else name
  end,
  formula = case id
    when 4 then '需要广告销量 ÷ 目标CVR'
    when 8 then '实际广告销量 < 需要广告销量 × 容差'
    when 10 then '广告销量 ÷ 近30天销量'
    when 12 then '广告销量 ÷ 点击'
    when 26 then '广告花费>下限 且（ACOS>第15项 或 广告销量=0）'
    else formula
  end,
  note = case id
    when 3 then '用于反推需要广告销量'
    else note
  end,
  updated_at = now()
where id in (3, 4, 8, 10, 12, 26);
