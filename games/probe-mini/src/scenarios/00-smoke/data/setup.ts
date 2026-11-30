import type { Side } from '@ocs-eastern/series/state-types'

export interface SmokeUnit {
  readonly id: string
  readonly side: Side
  readonly hex: string
  readonly attack: number
  readonly defense: number
  readonly movement: number
}

export interface SmokeSetup {
  readonly firstSide: Side
  readonly units: readonly SmokeUnit[]
}

export const SMOKE_SETUP: SmokeSetup = Object.freeze({
  firstSide: 'axis',
  units: Object.freeze([
    Object.freeze({ id: 'ax-1', side: 'axis' as const, hex: 'h1', attack: 3, defense: 4, movement: 4 }),
    Object.freeze({ id: 'sv-1', side: 'soviet' as const, hex: 'h3', attack: 2, defense: 3, movement: 4 }),
  ]),
})
