// backend/utils/enum.normalize.js
function normalizeLevelForSummary(qidOrName, level) {
  if (level == null) return null;
  const v = String(level).toLowerCase();
  const q = typeof qidOrName === 'number' ? qidOrName : (
    { TWOQ:1, PHQ9:2, '8Q':3, GAD7:4, ST5:6 }[qidOrName] ?? -1
  );

  switch (q) {
    case 4: // GAD-7 -> none|mild|moderate|severe
      return v; // mild|moderate|severe

    case 6: // ST-5 -> none_or_slight|moderate|severe
      if (['none','minimal','none_minimal','none_or_minimal','normal','low'].includes(v)) return 'normal';
      return v; // mild|moderate|severe


    case 2: // PHQ-9
      if (['none','minimal','none_or_minimal','normal'].includes(v)) return 'none_minimal';
      return v; // mild|moderate|severe

    case 3: // 8Q
      if (['none_minimal','none_or_minimal','minimal','normal'].includes(v)) return 'none';
      return v;

    case 1: // 2Q
      if (['none','minimal','none_minimal','normal'].includes(v)) return 'normal';
      return 'at_risk';

    default:
      return v;
  }
}

module.exports = { normalizeLevelForSummary };
