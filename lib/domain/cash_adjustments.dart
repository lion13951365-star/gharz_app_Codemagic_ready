int fundCashAdjustmentNet({required int unclaimed, required int shortage}) {
  return unclaimed - shortage;
}
