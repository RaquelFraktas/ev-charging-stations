export type Mode = 'demo' | 'live'

export interface AppConfig {
  live_available: boolean
  default_mode: Mode
  afdc_key: string
  ai_available: boolean
  vehicle: {
    name: string
    epa_range_miles: number
    default_working_range_miles: number
    max_dc_kw: number
    default_reserve_pct: number
    default_backup_floor_pct: number
    default_battery_pct: number
  }
  planner: { charge_window_pct: number; site_radius_m: number }
}

export interface Trip {
  id: string
  mode: Mode
  origin_label: string
  destination_label: string
  route: { encoded_polyline: string; distance_m: number; duration_s: number; source: string; fetched_at: string }
  station_count: number
  warnings: string[]
}

export interface Connector {
  type: string
  max_kw: number | null
  count: number
}

export interface Source {
  name: string
  id: string | number
  url: string | null
  as_of: string | null
  last_confirmed?: string | null
}

export interface StationView {
  id: string
  name: string
  network: string | null
  address: string | null
  lat: number
  lng: number
  category: 'dc' | 'l2'
  connectors: Connector[]
  station_status: { code: string; label: string; source: string | null }
  access: { public: boolean | null; restricted: boolean | null; detail: string | null; source: string | null }
  hours: { text: string | null; open_now: boolean | null; source: string | null }
  payment: {
    accepts_credit: boolean | null
    accepts_debit: boolean | null
    accepts_nfc: boolean | null
    cash_only: boolean | null
    cards: string[] | null
    pricing: string | null
    instructions: string | null
    source: string | null
  }
  amenities: { restroom: boolean | null; source: string | null }
  links: { operator: string | null; plugshare: string | null }
  sources: Source[]
  route: { offset_m: number; spur_m: number; spur_s: number; method: string }
  compatible: { connector: string; ports: number; ports_exact: boolean; max_kw: number | null; effective_kw: number | null }
  availability: {
    status: 'available' | 'occupied' | 'out_of_service' | 'unknown'
    label: string
    detail?: string
    total: number
    available: number | null
    out_of_service: number | null
    as_of: string | null
    source: string | null
  }
  eligible: boolean
  ineligible_reason: string | null
  leg: {
    miles_from_here: number
    minutes_from_here: number
    extra_miles: number
    extra_minutes: number
    arrival_pct: number
    reachable: boolean
  }
  directions_url: string
  cost?: number
  reason?: string
  via_primary?: { miles: number; minutes: number; method: string; arrival_pct: number; direction: string }
  same_site?: boolean
  preference_check?: { results: Record<string, 'yes' | 'no' | 'unknown'> }
}

export interface Plan {
  inputs: { battery_pct: number; reserve_pct: number; backup_floor_pct: number; range_miles: number; max_kw: number }
  destination: { miles_remaining: number; minutes_remaining: number; arrival_pct: number; reachable_with_reserve: boolean }
  primary: StationView | null
  backup: StationView | null
  backup_status: 'ok' | 'same_site_only' | 'none'
  headline: string
  notes: string[]
  dc_stations: StationView[]
  l2_stations: StationView[]
  position: { offset_m: number; off_route_m: number; lat: number; lng: number; source: string }
  notices: string[]
  checked_at: string
}

export interface AskResult {
  preferences: Record<string, unknown>
  primary: StationView | null
  backup: StationView | null
  backup_status: Plan['backup_status']
  alternatives: StationView[]
  notes: string[]
  unverified: string[]
  explanation: string
  model: string
}

export interface PlanSettings {
  battery_pct: number
  reserve_pct: number
  backup_floor_pct: number
  range_miles: number
}
