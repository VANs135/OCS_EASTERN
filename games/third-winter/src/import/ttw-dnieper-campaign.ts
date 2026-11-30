// TTW 1.9 随机事件表与 01「第聂伯河战役」开局状态。
// 事件原文取自 TTW_Exclusive_Rules_Living.pdf p.28–30 的文本层
// （资料库 TTBDATA NEW/_source_text/_ttw_living_clean.txt，行 4218–4582）；
// 剧本初值取自 TTW_Scenarios.pdf p.1 与 scenarios/01-dnepr-battles/{setup,objectives}.json。
// 这里只落数据，不实现事件结算。

export type RandomEventTable = 'common' | 'rare'

export interface TtwRandomEvent {
  readonly id: string
  readonly table: RandomEventTable
  readonly codes: readonly number[]
  readonly title: string
  readonly text: string
  readonly once: boolean
  readonly maxUses?: number
  readonly preconditions: readonly string[]
}

export const ttwRandomEventTable = {
  firstDie: { 1: 'common', 2: 'common', 3: 'common', 4: 'common', 5: 'rare', 6: 'no-event' },
  d66Reading: 'colored tens, white ones',
  conflict: 'lower-numbered-takes-precedence',
  common: [
    { id: 'C-11', codes: [11], title: 'Luftwaffe Reserves', once: false, preconditions: [],
      text: 'The Axis player receives two "Air" replacements this turn, in addition to what is received via the Replacement Table.' },
    { id: 'C-12-13', codes: [12, 13], title: 'Dispute', once: true, preconditions: [],
      text: 'Soviet commanders argue over the future strategic direction. No Front HQ can be changed to Offensive Posture this turn or next turn. Current status is unaffected. Front HQs can switch to Regrouping Posture normally. This event may only happen once. If it has already occurred, treat as "no event."' },
    { id: 'C-14', codes: [14], title: 'Hungarian Puppet Government', once: true, preconditions: ['year:1944'],
      text: 'The Hungarians are released from their geography limits (2.5c) and may move freely. Pre-condition: Must be 1944. If it is still 1943, or if the event has already occurred, treat as "no event."' },
    { id: 'C-15', codes: [15], title: 'Increased Tempo', once: false, preconditions: [],
      text: 'The Soviet player may switch any one Regrouping Front HQ to Offensive Posture for this one turn only. This can be done even if two Front HQs, the normal maximum, are already in Offensive Posture. In addition, 5 SPs are received in the hex with the Front HQ Marker. The Front returns to Regrouping Posture during the next Soviet Reinforcement Phase. This one turn does not count for the 3.3e Change Limits (minimum three turns in Regrouping Posture before the Front can switch to Offensive Posture).' },
    { id: 'C-16', codes: [16], title: 'Inertia', once: false, preconditions: [],
      text: 'The First Player from last turn automatically wins the initiative on this turn (as if they won the initiative die roll).' },
    { id: 'C-21', codes: [21], title: 'Initiative', once: false, preconditions: [],
      text: "The First Player for this turn will automatically win the initiative on next turn (as if they won next turn's initiative die roll)." },
    { id: 'C-22', codes: [22], title: 'Partisan Offensive!', once: false, preconditions: [],
      text: 'The Soviet player gets to immediately place three Trainbusting markers anywhere in Ukraine (outside Rumania), and the Axis player must remove 2 SP from the map. In addition, during this turn the Soviet player can add a +1 DRM to any two Combat die rolls (not Surprise rolls), which must be announced before any dice are thrown).' },
    { id: 'C-23', codes: [23], title: 'Luftwaffe Reserves Released', once: true, preconditions: [],
      text: 'The Axis player immediately places 1x Fw.190A at any Air Base, Active. This unit may only be received once. If it has already occurred, change this event to the Axis player receives 1 additional Air Repl during their Repl Phase this turn.' },
    { id: 'C-24-25', codes: [24, 25], title: 'Soviet Patrol Boat Raids', once: false, preconditions: [],
      text: 'Place 2 Trainbusting markers on any hex adjacent to the Dnepr River at or downriver of Dnepropetrovsk (D43.24 or D43.25 are the furthest upriver these may be placed). If all these Dnepr hexes are in Soviet control, then the Trainbusting markers may be placed adjacent to the Estuary hexes between Nikolaev and Odessa (the estuaries beginning at D7.05, D2.05, C60.05, and the two beginning at C56.05).' },
    { id: 'C-26', codes: [26], title: 'Extra Lend-Lease', once: false, preconditions: [],
      text: 'The Soviet player receives two "Air" replacements this turn, in addition to what is received via the Replacement Table.' },
    { id: 'C-31-32', codes: [31, 32], title: 'Stalin Impatience', once: false, preconditions: [],
      text: 'One Front on Offensive Posture must conduct three ground combat attacks (using the Combat Table) which expend not less than 6 SP (total for all three) during this turn. Penalty for not making the attacks: During Clean-Up, the Soviet player rolls one die and removes that many Reserve markers from play (take units out of Reserve if necessary, to satisfy the result). These Reserve markers are unavailable during the next game turn and return to play in the Soviet Reinforcement Phase the turn after that.' },
    { id: 'C-33-34', codes: [33, 34], title: 'Hitler Demands Action', once: false, preconditions: [],
      text: 'The Axis player must conduct a ground combat attack against a named location (city or village) or a hex containing a Hedgehog marker during this turn. An attack of any size will fulfill this event. Penalty for not making the attack: During Clean-Up, the Axis player rolls one die and removes that many Reserve markers from play (take units out of Reserve if necessary, to satisfy the result). Reserve markers are unavailable during the next game turn and return to play in the Axis Reinforcement Phase the turn after that.' },
    { id: 'C-35', codes: [35], title: 'Extra Lend-Lease', once: false, maxUses: 2, preconditions: [],
      text: 'The Soviet player receives a B-25 counter. This event may happen twice during the game. If rolled a third or subsequent time, treat it as "no event."' },
    { id: 'C-36', codes: [36], title: 'Surprise!', once: false, preconditions: [],
      text: 'Roll a die. An odd result gives the "Surprise" result to the Soviets, an even result to the Axis player. The next ground combat by your opponent that results in "Attacker Surprise" is switched to "Defender Surprise" keeping the same odds column shift. This effect is available only this turn.' },
    { id: 'C-41-42', codes: [41, 42], title: 'Re-Roll Counter', once: true, preconditions: [],
      text: 'Roll a die. Odd result gives the "Re-Roll" counter to the Soviet player, even result to the Axis player. The Re-Roll counter may be used at any time by the possessing player to re-roll any ONE dice roll (Supply, Reinforcement, Flak, Air Combat, Barrage, Surprise or Combat roll). It may not be used to re-roll Initiative. Once used, however, it is immediately given to your opponent who may then use it at their discretion. The Re-Roll counter can be held onto as long as a player wishes. It may be passed back and forth any number of times throughout the remainder of the game. This event only happens once.' },
    { id: 'C-43', codes: [43], title: 'Lend-Lease Interruption', once: false, preconditions: [],
      text: 'The Soviet player receives 2 fewer SP from their supply roll this turn, and one fewer Eq from the Replacement roll (if there are more than one, Soviet player choice).' },
    { id: 'C-44-45', codes: [44, 45], title: 'Extra Fuel', once: false, preconditions: [],
      text: 'Roll a die. An odd result gives the "Extra Fuel" result to the Soviets, even result to the Axis player. Two multi-step formations may be fueled this turn at no SP cost.' },
    { id: 'C-46', codes: [46], title: 'Weird Things Happen in War', once: false, preconditions: [],
      text: "Each player chooses three of their opponent's multi-unit formations, the Soviet player designating numbers 1-3 and the Axis numbers 4-6. Roll a die to determine which one of the six has ALL its units immediately DGed. Players get no special fog of war information before making their choices." },
    { id: 'C-51', codes: [51], title: 'Partisan Attack', once: false, preconditions: [],
      text: 'The Soviet Player chooses any one Air Base that is in the Ukraine (outside Rumania). All aircraft at the Air base must go Inactive and may not Refit during this turn.' },
    { id: 'C-52', codes: [52], title: 'Partisan Attack', once: false, preconditions: [],
      text: 'The Axis Rail Cap is reduced by 2 this turn only.' },
    { id: 'C-53', codes: [53], title: 'Anti-Partisan Operations', once: false, preconditions: [],
      text: 'The Axis player must remove three steps of units to counter partisan activities. The steps must be Attack-Capable and cannot be Police or Security units. Roll one die for each step to determine how many turns in the future the units return (treat each as a successful Breakout). A Partisan Random Event (#22, 51 & 52) rolled during turns when any of these units will be off map becomes "No Event." Creating Breakdown units to comply with this event is permitted.' },
    { id: 'C-54', codes: [54], title: 'Plentiful Ammo', once: false, preconditions: [],
      text: 'Up to six Axis artillery barrages conducted during this turn have their artillery barrage costs reduced by 2T per barrage.' },
    { id: 'C-55-56', codes: [55, 56], title: 'Hero', once: false, preconditions: [],
      text: 'The player that wins the initiative roll gets a "+1 AR" counter. This must be placed immediately on any unit, raising that unit\'s AR value by 1 for this turn. Remove the counter during the Clean Up Phase of the Second Player Turn.' },
    { id: 'C-61', codes: [61], title: 'Axis Fortification Effort', once: false, preconditions: [],
      text: 'The Axis player receives 5 Hedgehog markers in addition to any received via the Replacement Table. They are placed in the same manner as Hedgehogs received via the Special Replacements Table.' },
    { id: 'C-62', codes: [62], title: 'Soviet Logistics Problems', once: false, preconditions: [],
      text: 'Move any one Artillery Barrage Marker backwards two turns so it will be available that much later. If any Barrage Markers are currently "Ready," select one at random to move backwards two turns. If no Barrage Marker is "Ready," select the one that is closest. If more than one is equally closes to being "Ready," select one at random.' },
    { id: 'C-63-64', codes: [63, 64], title: 'High Initiative', once: false, preconditions: [],
      text: 'The Axis Player may have one additional Kampfgruppe operate during the Reaction Phase of this turn (add one to the die roll result after halving and rounding down).' },
    { id: 'C-65-66', codes: [65, 66], title: 'Low Initiative', once: false, preconditions: [],
      text: 'No Axis Kampfgruppen may operate during the Reaction Phase of this turn (unless using a Reserve Marker).' },
  ] as const,
  rare: [
    { id: 'R-11-12', codes: [11, 12], title: 'RVGK Reinforces Ukraine', once: false, preconditions: ['front:offensive'],
      text: 'The Soviet player receives an additional 10 SP in the hex of any Front HQ in Offensive Posture. Precondition: A Front HQ must be in Offensive Posture. If not, treat as "no event."' },
    { id: 'R-13-14', codes: [13, 14], title: 'Crimean Troops', once: false, preconditions: ['rumania:axis-ally'],
      text: 'Germany accelerates the evacuation of the Crimea. Receive 5x German Pax and 3x Ally Pax (as long as Rumania is still an Axis Ally) in addition to those received from the Replacement Table.' },
    { id: 'R-15', codes: [15], title: 'OKH Reinforces Ukraine', once: true, preconditions: [],
      text: 'German reserves arrive: 8x Pax and 1x Air step in addition to those received from the Replacement Table. Also, if not yet in play, 1st Mountain Division arrives by rail (no Rail Cap cost). Pre-condition: This is a one-time event. If it has already happened, treat as "no event."' },
    { id: 'R-16-21', codes: [16, 17, 18, 19, 20, 21], title: 'Rumanian Sudden Surrender', once: true, preconditions: ['year:1944', 'rumania:not-surrendered'],
      text: 'All Rumanian air units are removed immediately. Rumanian ground units are removed at the end of the game turn— they cannot move, attack, or barrage this turn, but can defend normally if attacked. Pre-condition: Must be 1944. If it is still 1943, or if Rumania has already surrendered, treat as "no event." The Soviet player receives 2 VP for a Rumanian surrender.' },
    { id: 'R-22-23', codes: [22, 23], title: 'No Retreat!', once: false, preconditions: ['kiev:axis-controlled'],
      text: 'Hitler insists Kiev be held at all costs to prevent further Ukrainian revolts. Immediately place 3 SP and two fortress units (if available) in the city. Kiev also becomes a fortress city (2.4a) if it isn\'t already. Pre-condition: At least one hex of Kiev must be Axis-controlled. If not, the Axis player selects the Axis-controlled city with the closest Soviet Attack-Capable combat unit to become a Fortress as described in the first bullet of 2.4a.' },
    { id: 'R-24-25', codes: [24, 25], title: 'OKW Reinforces Ukraine', once: false, preconditions: [],
      text: 'German reserves arrive: 2x AR4 Eq and 2x AR5 Eq in addition to those received from their Replacement Roll.' },
    { id: 'R-26', codes: [26], title: 'Crisis Off-Map', once: true, preconditions: [],
      text: "Hitler heeds the warnings over Army Group Center's panzer reserves. During the Reinforcement Phase, the Axis must remove one panzer and one PG division. The selected divisions must have at least 8 Combat Units (between them) on the map. They return as reinforcements three turns from now, but with two fewer Combat Units (select two randomly which will be placed in the Dead Pile upon return.) Pre-condition: This is a one-time event. If it has already happened, treat as \"no event.\"" },
    { id: 'R-31-32', codes: [31, 32], title: 'Ploesti Raids Ineffective', once: false, preconditions: [],
      text: 'The Axis receives 5 SP in Lvov immediately.' },
    { id: 'R-33-34', codes: [33, 34], title: 'STAVKA Prioritizes Air', once: false, preconditions: [],
      text: 'Soviet air strength is boosted. Immediately rebuild up to five air units to full strength from the Dead Pile.' },
    { id: 'R-35-36', codes: [35, 36], title: 'Rumania Adopts National Defense Footing', once: true, preconditions: [],
      text: 'Rumanian units are released from their geography limits (2.5a) and may move freely. Also, the Axis player may immediately place nine Level-1 Hedgehogs along the western bank of the Dnestr River (adjacent to the river from A10.10 to C50.04 inclusive). Pre-condition: This is a one-time event. If it has already happened, treat as "no event."' },
    { id: 'R-41-42', codes: [41, 42], title: 'Hitler Directive #53', once: true, preconditions: ['year:1944'],
      text: 'All available fortress units and up to five alert units (if available) are immediately deployed in minor or major cities controlled by the Axis. Pre-condition: Must be 1944. If it is still 1943, or if the event has already occurred, treat as "no event." (Note: This directive was actually issued 8 March 1944.)' },
    { id: 'R-43-44', codes: [43, 44], title: 'Civilian Panic', once: false, preconditions: [],
      text: 'Due to refugees clogging the streets, Axis ground units must stop moving if they enter a minor or major city hex this turn (whether traveling by Rail or ground movement). Limited to city hexes within 20 hexes of a Soviet Combat unit.' },
    { id: 'R-45-46', codes: [45, 46], title: 'Scorched Earth', once: false, preconditions: [],
      text: "The Axis player immediately places three Axis Trainbusting markers within four hexes of any Axis Combat Unit. They are removed during the Soviet Player's Clean Up Phase." },
    { id: 'R-51-52', codes: [51, 52], title: 'Extra Lend-Lease', once: false, preconditions: [],
      text: 'The Soviet player receives one AR4 and one AR5 Eq replacements this turn, in addition to what is received via the Replacement Table.' },
    { id: 'R-53-54', codes: [53, 54], title: 'Rumanian Rail Collapse', once: true, preconditions: ['year:1944'],
      text: 'All Rumanian rail lines (that enter even one hex of Rumania) are treated as if they have a permanent Trainbusting Marker for the remainder of the game. Pre-condition: Must be 1944. If it is still 1943, or if the event has already happened, treat as "no event."' },
    { id: 'R-55-56', codes: [55, 56], title: 'Front Commander Killed', once: false, preconditions: [],
      text: 'One Front on Offensive Posture must immediately go on Regrouping Posture for this turn only. Randomly select if more than one Front is in Offensive Posture. It returns to Offensive next turn, but the missed turn counts against its total of 9 before going Regrouping.' },
    { id: 'R-61-62', codes: [61, 62], title: 'Front Offensive Success', once: false, preconditions: [],
      text: 'Randomly select a Front currently on Offensive Posture. It may stay on Offense two additional turns (up to 11) before being required to switch to Regrouping Posture. This event may happen more than once, but no Front may be on Offense for more than 11 turns.' },
    { id: 'R-63-64', codes: [63, 64], title: 'Front Offensive Curtailed', once: false, preconditions: [],
      text: 'The Axis player chooses a Front currently on Offensive Posture. It may stay on Offense two fewer turns (up to 7) before being required to switch to Regrouping Posture. If it has already been on Offense for 7 turns, the change is immediate.' },
    { id: 'R-65-66', codes: [65, 66], title: 'Dismissal by Hitler', once: false, preconditions: [],
      text: 'A German Army Commander has been dismissed by Hitler. The Axis player rolls one die and removes that many Reserve markers from play (take units out of Reserve if necessary, to satisfy the result). The markers return to play in the Axis Reinforcement Phase of the next turn.' },
  ] as const,
} as const

export interface CampaignEventTable {
  firstDie: Record<number, 'common' | 'rare' | 'no-event'>
  d66Reading: string
  conflict: string
  common: readonly TtwRandomEvent[]
  rare: readonly TtwRandomEvent[]
}

export const dnieperEventTable: CampaignEventTable = {
  firstDie: { ...ttwRandomEventTable.firstDie },
  d66Reading: ttwRandomEventTable.d66Reading,
  conflict: ttwRandomEventTable.conflict,
  common: ttwRandomEventTable.common.map((event) => ({ table: 'common', ...event })),
  rare: ttwRandomEventTable.rare.map((event) => ({ table: 'rare', ...event })),
}

// TTW Scenario 1 Special Scenario Rules（p.1）：
// 26 Sep 是 1st/2nd Ukr 进攻姿态第 3 回合、3rd Ukr 退守第 3 回合、4th Ukr 退守第 2 回合。
export const dnieperFrontPostures = [
  { front: 1, posture: 'offensive', turnsInPosture: 3 },
  { front: 2, posture: 'offensive', turnsInPosture: 3 },
  { front: 3, posture: 'regrouping', turnsInPosture: 3 },
  { front: 4, posture: 'regrouping', turnsInPosture: 2 },
] as const

// TTW Scenario 1 Soviet Set-Up Information（p.1）：1st/2nd Ready，3rd/4th 在 “2” 格。
export const dnieperBarrageInitial = [
  { front: 1, state: 'ready', trackSlot: null },
  { front: 2, state: 'ready', trackSlot: null },
  { front: 3, state: 'track', trackSlot: 2 },
  { front: 4, state: 'track', trackSlot: 2 },
] as const

export interface CampaignGap { code: string; note: string }

export interface DeadPileEntry {
  ref: string
  definition: string
  name: string
  side: string | null
  kind: string
  re: number | null
}

export interface DefinitionLookup {
  definition: string
  name: string
  side: string | null
  kind: string
  re: number | null
}

export interface CampaignStateInput {
  gaps: readonly CampaignGap[]
  deadPile: readonly { ref: string }[]
  objectives: unknown
  reinforcementSchedule: unknown
  resolveDefinition: (ref: string) => DefinitionLookup | null
  frontHqIds: Readonly<Record<number, string>>
  turnDates: ReadonlyMap<number, string>
  reserveCounts: { axis: number; soviet: number }
}

const asObject = (value: unknown): Record<string, unknown> | null =>
  value !== null && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : null
const asArray = (value: unknown): readonly unknown[] => Array.isArray(value) ? value : []
const asNumber = (value: unknown): number | null =>
  typeof value === 'number' && Number.isFinite(value) ? value : null

// TTW SR §1.9, Common and Rare Events. These printed awards are added to the main table.
const campaignEventEffects = {
  'C-11': [{ kind: 'replacement', side: 'axis', air: 2 }],
  'C-16': [{ kind: 'autoInitiative', side: 'lastFirst', when: 'this' }],
  'C-26': [{ kind: 'replacement', side: 'soviet', air: 2 }],
  'C-35': [{ kind: 'aircraft-arrival', side: 'soviet', ref: 'Sov B-25' }],
  'C-63-64': [{ kind: 'kgReaction', delta: 1 }],
  'C-65-66': [{ kind: 'kgReaction', lock: true }],
  'R-13-14': [{ kind: 'replacement', side: 'axis', pax: 5 },
    { kind: 'replacement', side: 'axis', ally: 3, requiresAxisRomania: true }],
  'R-15': [{ kind: 'replacement', side: 'axis', pax: 8, air: 1 },
    { kind: 'reinforcement-arrival', side: 'axis', ref: 'Ge 1 Mtn Div' }],
  'R-24-25': [{ kind: 'replacement', side: 'axis', eq: [4, 4, 5, 5] }],
  'R-51-52': [{ kind: 'replacement', side: 'soviet', eq: [4, 5] }],
} satisfies Record<string, object[]>

function campaignEventRows(rows: readonly TtwRandomEvent[]) {
  return rows.map((row) => ({
    ...row,
    effects: (campaignEventEffects as Record<string, object[]>)[row.id] ??
      [{ kind: 'unimplemented-event', id: row.id }],
  }))
}

/** TTW S01 Arrival Schedule, Axis Player Booklet, 5 Oct 43 / 5 Apr 44. */
function replacementSchedule(input: unknown, gaps: CampaignGap[]) {
  const awards = []
  for (const rawGroup of asArray(input)) {
    const group = asObject(rawGroup)
    if (!group || group.phase !== 'reinforce') continue
    for (const rawAward of asArray(group.replacements)) {
      const award = asObject(rawAward)
      const rating = Number(/^AR([1-6]) Eq$/.exec(String(award?.type))?.[1])
      const turn = asNumber(group.turn)
      const side = group.side
      const source = typeof award?.source === 'string' ? award.source : ''
      const quantity = asNumber(award?.qty)
      const byFace = asObject(award?.qty_by_roll)
      const quantities = byFace && [1, 2, 3, 4, 5, 6].map((face) => asNumber(byFace[face]))
      const valid = (value: number | null): value is number =>
        value !== null && Number.isSafeInteger(value) && value >= 0
      if (turn && Number.isSafeInteger(turn) && (side === 'axis' || side === 'soviet') && rating && source) {
        if (valid(quantity)) {
          awards.push({ turn, side, rating, source, quantity })
          continue
        }
        if (award?.roll === '1d6' && quantities && quantities.every(valid)) {
          awards.push({ turn, side, rating, source, quantities })
          continue
        }
      }
      gaps.push({ code: 'replacement-schedule-row', note: `未能解析回合 ${turn} 的补员：${String(award?.type)}` })
    }
  }
  return awards
}

/** 01 开局需要、但引擎目前没有的事件/终局状态。只从剧本与资料库赋值，缺项进 gaps。 */
export function buildDnieperCampaignState(input: CampaignStateInput) {
  const gaps = [...input.gaps]
  const objectives = asObject(input.objectives) ?? {}
  const vp = asObject(objectives.vp) ?? {}
  const terminal = asObject(objectives.terminal) ?? {}
  const sudden = asObject(terminal.autoVictory) ?? {}
  const scheduledReplacements = replacementSchedule(input.reinforcementSchedule, gaps)

  const deadPile: DeadPileEntry[] = []
  for (const entry of input.deadPile) {
    const resolved = input.resolveDefinition(entry.ref)
    if (!resolved) {
      gaps.push({ code: 'dead-pile-definition', note: `Dead Pile 条目无法在原素材唯一解析：${entry.ref}` })
      continue
    }
    deadPile.push({ ref: entry.ref, ...resolved })
  }

  const fronts = []
  for (const initial of dnieperFrontPostures) {
    const hqId = input.frontHqIds[initial.front]
    if (!hqId) {
      gaps.push({ code: 'front-hq-unresolved', note: `未找到 ${initial.front} 号乌克兰方面军 HQ 实例` })
      continue
    }
    fronts.push({
      front: initial.front,
      hqId,
      side: 'soviet',
      posture: initial.posture,
      turnsInPosture: initial.turnsInPosture,
      minTurnsInPosture: 3,
      maxOffensiveTurns: 9,
      lockOffensiveUntilTurn: null,
    })
  }

  const barrageMarkers = []
  for (const initial of dnieperBarrageInitial) {
    const hqId = input.frontHqIds[initial.front]
    if (!hqId) continue
    barrageMarkers.push({
      front: initial.front,
      frontHqId: hqId,
      markerId: `barrage:${hqId}`,
      state: initial.state,
      trackSlot: initial.trackSlot,
      readyTurn: null,
    })
  }

  const reserveMarkers = (['soviet', 'axis'] as const).flatMap((side) =>
    Array.from({ length: input.reserveCounts[side] }, (_, index) => ({
      id: `reserve:${side}:${index + 1}`,
      side,
      state: 'available',
      returnTurn: null,
    })))

  const aprilTurns = [...input.turnDates]
    .filter(([, date]) => date.startsWith('1944-04'))
    .map(([turn]) => turn)
    .sort((left, right) => left - right)
  if (aprilTurns.join(',') !== '56,57,58,59,60,61,62,63') {
    gaps.push({ code: 'april-turn-dates', note: `4 月回合日期未覆盖 56–63：${aprilTurns.join(',') || '空'}` })
  }

  return {
    gaps,
    events: {
      table: {
        ...dnieperEventTable,
        common: campaignEventRows(dnieperEventTable.common),
        rare: campaignEventRows(dnieperEventTable.rare),
      },
      onceUsed: {},
      pending: [],
    },
    initiative: {
      firstTurn: { first: 'soviet', source: 'TTW Scenario 1 General Information' },
      rolls: null,
      winner: null,
      election: null,
      lastFirstPlayer: null,
      autoWin: null,
      heroCounter: null,
    },
    fronts,
    postureChangeLog: [],
    barrageMarkers,
    trainbusting: [],
    reserveMarkers,
    replacementPools: {
      axis: { pax: 0, allyPax: 0, eq4: 0, eq5: 0, air: 0, special: 0 },
      soviet: { pax: 0, allyPax: 0, eq4: 0, eq5: 0, air: 0, special: 0 },
      source: '剧本 01 未给开局替换持有；按 0 起账，事件/替换表掷骰再入池',
    },
    replacementSchedule: scheduledReplacements,
    deadPile,
    vp: {
      start: asNumber(vp.start) ?? 0,
      score: asNumber(vp.start) ?? 0,
      ledger: [],
      sources: asArray(objectives.vpSources),
      bands: asArray(terminal.bands),
      terminal: {
        turn: asNumber(terminal.turn),
        suddenDeath: {
          axisAtOrBelow: asNumber(sudden.axis_win_at_or_below),
          sovietAtOrAbove: asNumber(sudden.soviet_win_at_or_above),
        },
        note: typeof terminal.note === 'string' ? terminal.note : null,
      },
    },
    weather: {
      ground: 'dry',
      flight: 'normal',
      mudStreak: 0,
      mudStreakMonth: null,
      april: {
        turns: aprilTurns,
        dryFaces: [1, 2],
        mudFaces: [3, 4, 5, 6],
        endOnStreak: 3,
        source: 'TTW Axis Booklet p.1 Weather Table; TTW rules 1.8',
      },
    },
  }
}
