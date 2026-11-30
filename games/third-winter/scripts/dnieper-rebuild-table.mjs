// TTW 1.7a / OCS 13.5 rebuild cost rows for Scenario 01.
// The authoritative rows live on Soviet/Axis Player Booklet p.3; this module only
// classifies a printed counter into one row. It never recomputes combat values.

const ALLY_NATIONS = new Set(['Rum', 'Hun'])

function numberOf(value) {
  const parsed = Number(value)
  return Number.isFinite(parsed) ? parsed : 0
}

function printedStepsOf(summary) {
  if (summary.kind === 'aircraft') return 2
  if (summary.kind !== 'land') return 1
  return Math.max(1, numberOf(summary.re) || 1)
}

function isBreakdown(summary) {
  return (summary.abilities ?? []).includes('breakdown_regiment') ||
    /Breakdown|拆分/i.test(summary.name ?? '')
}

function isTiger(summary, nation) {
  return nation === 'Ge' && ((summary.abilities ?? []).includes('heavy_tank') ||
    /Tiger/i.test(summary.name ?? ''))
}

function isAlert(summary) {
  return (summary.abilities ?? []).includes('alert_battalion') ||
    /(^|\s)Alert(\s|$)/i.test(summary.name ?? '')
}

/** Printed-face identity used by OCS 13.9-1: values, type class, and step count. */
export function faceKeyOf(summary, steps) {
  return JSON.stringify({
    category: summary.category ?? null,
    combatClass: summary.combatClass ?? null,
    antiTank: summary.antiTank ?? null,
    combat: summary.combatStats ?? null,
    move: summary.moveStats ?? null,
    mobility: summary.moveProfile?.mobility ?? null,
    moveFaceMobility: summary.moveFaceProfile?.mobility ?? null,
    steps,
  })
}

function classify(summary, raw, nation) {
  const name = summary.name ?? ''
  const category = summary.category ?? raw?.combat_category ?? ''
  const kind = summary.kind
  const steps = printedStepsOf(summary)

  if (kind === 'aircraft') return { cost: { air: 1 }, special: null }
  if (kind === 'hq') return { cost: { sr: 1 }, special: 'hq' }
  if (kind === 'air-army-hq' || kind === 'luftflotte-hq') return { rebuildable: false, reason: 'command-hq' }
  if (isBreakdown(summary)) return { rebuildable: false, reason: 'breakdown-returns-to-pool' }
  if (/Fortress|Fort Rgt|Remnant/i.test(name)) return { rebuildable: false, reason: 'returns-to-pool' }
  if ((summary.abilities ?? []).includes('indestructible')) return { rebuildable: false, reason: 'indestructible' }
  if (/Wagon/i.test(name)) return { rebuildable: false, reason: 'wagon-no-rebuild' }
  if (/^Cos\s|Cossack/i.test(name) || /^Slovak\s/i.test(name)) {
    return { rebuildable: false, reason: 'ttw-no-rebuild' }
  }
  if (isTiger(summary, nation)) return { cost: { sr: 1 }, special: 'tiger' }
  if (isAlert(summary)) return { cost: { sr: 1 }, special: null }
  if (/Truck/i.test(name)) return { cost: { eq: 1 }, special: null }
  if (category === 'aa' || /Flak/i.test(name)) {
    return { cost: { sr: 1 }, special: nation === 'Ge' || nation === 'Rum' || nation === 'Hun' ? 'flak' : 'aa' }
  }
  if (/Pontoon/i.test(name)) {
    return nation === 'Sov' ? { cost: { sr: 1 }, special: 'pontoon' } : { cost: { eq: 1 }, special: null }
  }
  if (/Pio/i.test(name)) return { cost: { pax: 1 }, special: null }
  if (/Rail Repair/i.test(name) || /(^|\s)RR Rgt$/i.test(name)) return { cost: { pax: 1 }, special: null }
  if (/Assault/i.test(name)) return { cost: { sr: 1 }, special: 'assault' }

  if (category === 'arty') {
    if (/SP Arty|RR Arty|Rail Arty/i.test(name)) return { cost: { eq: 1 }, special: null }
    if (/Katy|Werfer/i.test(name)) return { cost: { sr: 1 }, special: 'artillery' }
    if (/Mort Bde/i.test(name)) return { cost: { sr: 1 }, special: 'artillery' }
    if (/Mort Rgt/i.test(name)) {
      return raw?.formation ? { cost: { eq: 1 }, special: 'artillery' }
        : { cost: { sr: 1 }, special: 'artillery' }
    }
    if (/Arty Div/i.test(name)) return { cost: { sr: 1 }, special: 'artillery' }
    if (/Arty Bde/i.test(name)) return { cost: { sr: 1 }, special: 'artillery' }
    if (/Arty Rgt/i.test(name)) {
      return raw?.formation ? { cost: { eq: 1 }, special: 'artillery' }
        : { cost: { sr: 1 }, special: 'artillery' }
    }
    if (/Arty Bn/i.test(name)) return { cost: { sr: 1 }, special: 'artillery' }
  }
  if (category === 'at') return { cost: { eq: 1 }, special: null }
  if (category === 'recon') {
    // TTW p.3: Axis Motorcycle/Krad Bn is 2x Pax, Soviet Motorcycle Rgt is 1x Eq, Aufk is 1x Eq.
    if (nation !== 'Sov' && /MC|Motorcycle|Krd/i.test(name)) return { cost: { pax: 2 }, special: null }
    return { cost: { eq: 1 }, special: null }
  }
  // TTW SR §1.7a requires both costs listed in the Axis and Soviet Player Booklets, p.3.
  if ((nation === 'Ge' && /\bPG Rgt\b/i.test(name)) ||
      (nation === 'Sov' && /\bMech (?:Inf )?Bde\b/i.test(name))) {
    return { cost: { eq: 1, pax: 1 }, special: null }
  }
  if (category === 'armor') return { cost: { eq: 1 }, special: null }
  if (category === 'cav') return { cost: { pax: 2 }, special: null }
  if (category === 'mtn') {
    return /Div/i.test(name) ? { cost: { pax: 2, perStep: true }, special: null }
      : { cost: { eq: 1 }, special: null }
  }
  if (category === 'mech') {
    if (/Mech Bde/i.test(name)) return { cost: { eq: 1 }, special: null }
    // Axis row is "2x Pax per step"; Soviet row is a flat "2x Pax" Motorized Infantry Bde.
    if (/Mot Inf Rgt/i.test(name)) return { cost: { pax: 2, perStep: true }, special: null }
    if (/Mot Inf/i.test(name)) return { cost: { pax: 2 }, special: null }
  }
  if (category === 'infantry' || category === 'inf' || category === 'other') {
    if (/UR Bde/i.test(name)) return { cost: { pax: 1 }, special: null }
    if (/BC Bn/i.test(name)) return { cost: { eq: 1 }, special: null }
    if (/LW Fld Div/i.test(name)) return { cost: { pax: 1, perStep: true }, special: null }
    if (/Sec Div/i.test(name)) return { cost: { pax: 2, perStep: true }, special: null }
    if (/Ers Bn|KM Bn|Kor Bn|Bdr Rgt|Pol Rgt/i.test(name)) return { cost: { pax: 1 }, special: null }
    if (/Div/i.test(name)) return { cost: { pax: 2, perStep: true }, special: null }
    if (/Bde|Rgt|KG/i.test(name)) return { cost: { pax: 2 }, special: null }
    if (/Bn/i.test(name)) return { cost: { pax: 1 }, special: null }
  }
  return { cost: null, special: null }
}

export function rebuildProfile(summary, raw) {
  const nation = raw?.nation ?? ''
  const row = classify(summary, raw, nation)
  const steps = printedStepsOf(summary)
  const cost = row.cost ?? null
  return {
    printedSteps: steps,
    rebuildable: row.rebuildable !== false && cost !== null,
    reason: row.reason ?? (cost === null ? 'cost-unavailable' : null),
    isBreakdown: isBreakdown(summary),
    isAircraft: summary.kind === 'aircraft',
    nation,
    allyEligible: ALLY_NATIONS.has(nation),
    ar: numberOf(raw?.front?.AR) || numberOf(raw?.back?.AR),
    isGermanTiger: isTiger(summary, nation),
    isAlert: isAlert(summary),
    faceKey: faceKeyOf(summary, steps),
    special: row.special ?? null,
    cost,
  }
}
