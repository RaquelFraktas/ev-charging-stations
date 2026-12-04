import { useCallback, useEffect, useState } from 'react'
import { api, getDeviceLocation, type PlacePoint, type PositionInput } from './api'
import type { AppConfig, Mode, Plan, PlanSettings, Trip } from './types'
import { StationCard } from './components/StationCard'
import { RouteMap } from './components/RouteMap'
import { AskBox } from './components/AskBox'
import { PlaceInput } from './components/PlaceInput'

const STORE_KEY = 'ev-trip-planner:v1'

interface Saved {
  tripId?: string
  settings?: PlanSettings
}

function loadSaved(): Saved {
  try {
    return JSON.parse(localStorage.getItem(STORE_KEY) || '{}')
  } catch {
    return {}
  }
}

function save(s: Saved) {
  try {
    localStorage.setItem(STORE_KEY, JSON.stringify(s))
  } catch {
    /* storage unavailable: fine */
  }
}

type Tab = 'dc' | 'l2' | 'map' | 'assumptions'

export default function App() {
  const [config, setConfig] = useState<AppConfig | null>(null)
  const [trip, setTrip] = useState<Trip | null>(null)
  const [plan, setPlan] = useState<Plan | null>(null)
  const [settings, setSettings] = useState<PlanSettings>({ battery_pct: 80, reserve_pct: 20, backup_floor_pct: 20, range_miles: 175 })
  const [position, setPosition] = useState<PositionInput>({})
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [editing, setEditing] = useState(false)

  useEffect(() => {
    api
      .config()
      .then(async (cfg) => {
        setConfig(cfg)
        const saved = loadSaved()
        const s = saved.settings ?? {
          battery_pct: cfg.vehicle.default_battery_pct,
          reserve_pct: cfg.vehicle.default_reserve_pct,
          backup_floor_pct: cfg.vehicle.default_backup_floor_pct,
          range_miles: cfg.vehicle.default_working_range_miles,
        }
        setSettings(s)
        if (saved.tripId) {
          try {
            const res = await api.plan(saved.tripId, s, {})
            setTrip(res.trip)
            setPlan(res.plan)
          } catch {
            save({ settings: s })
          }
        }
      })
      .catch((e) => setError(`Can't reach the server: ${e.message}`))
  }, [])

  const runPlan = useCallback(
    async (t: Trip, s: PlanSettings, pos: PositionInput, refresh: boolean) => {
      setBusy(refresh ? 'Refreshing plan…' : 'Planning…')
      setError(null)
      try {
        const res = await api.plan(t.id, s, pos)
        setTrip(res.trip)
        setPlan(res.plan)
        save({ tripId: t.id, settings: s })
      } catch (e) {
        setError((e as Error).message)
      } finally {
        setBusy(null)
      }
    },
    [],
  )

  async function startTrip(mode: Mode, origin: PlacePoint, destination: PlacePoint, s: PlanSettings) {
    setBusy(mode === 'live' ? 'Finding route and chargers (this can take ~20 s)…' : 'Loading demo route…')
    setError(null)
    try {
      const t = await api.createTrip(mode, origin, destination)
      setSettings(s)
      setPosition({})
      setEditing(false)
      await runPlan(t, s, {}, false)
    } catch (e) {
      setError((e as Error).message)
      setBusy(null)
    }
  }

  if (!config) {
    return <main className="shell">{error ? <p className="error">{error}</p> : <p className="muted">Loading…</p>}</main>
  }

  if (!trip || !plan || editing) {
    return (
      <main className="shell">
        <Header config={config} trip={null} />
        <SetupForm config={config} initial={settings} trip={trip} busy={busy} error={error} onStart={startTrip} onCancel={trip ? () => setEditing(false) : undefined} />
      </main>
    )
  }

  const controlProps = {
    trip,
    plan,
    settings,
    setSettings,
    position,
    setPosition,
    busy,
    onRefresh: (pos: PositionInput) => runPlan(trip, settings, pos, true),
  }

  return (
    <main className="shell">
      <Header config={config} trip={trip} onEdit={() => setEditing(true)} />
      {trip.mode === 'demo' && <p className="demo-banner">DEMO MODE: fictional stations on a fixed NYC → Orlando route. Not for real navigation.</p>}
      <Controls part="top" {...controlProps} />
      {error && <p className="error">{error}</p>}
      <Decision plan={plan} />
      <Controls part="bottom" {...controlProps} />
      {config.ai_available && <AskBox onAsk={(q) => api.ask(trip.id, q, settings, position)} />}
      <Details trip={trip} plan={plan} config={config} />
    </main>
  )
}

function Header({ config, trip, onEdit }: { config: AppConfig; trip: Trip | null; onEdit?: () => void }) {
  return (
    <header className="topbar">
      <div>
        <h1>EV Road Trip</h1>
        <p className="muted small">{config.vehicle.name}</p>
      </div>
      {trip && (
        <div className="trip-summary">
          <span className={`mode ${trip.mode}`}>{trip.mode === 'demo' ? 'DEMO' : 'LIVE'}</span>
          <span className="small">→ {trip.destination_label}</span>
          {onEdit && (
            <button className="btn small" onClick={onEdit}>
              Edit trip
            </button>
          )}
        </div>
      )}
    </header>
  )
}

function SetupForm({
  config,
  initial,
  trip,
  busy,
  error,
  onStart,
  onCancel,
}: {
  config: AppConfig
  initial: PlanSettings
  trip: Trip | null
  busy: string | null
  error: string | null
  onStart: (mode: Mode, origin: PlacePoint, destination: PlacePoint, s: PlanSettings) => void
  onCancel?: () => void
}) {
  const [mode, setMode] = useState<Mode>(trip?.mode ?? config.default_mode)
  const [origin, setOrigin] = useState<PlacePoint>({ label: 'New York, NY' })
  const [destination, setDestination] = useState<PlacePoint>({ label: trip?.destination_label ?? 'Orlando, FL' })
  const [battery, setBattery] = useState(initial.battery_pct)
  const [locMsg, setLocMsg] = useState<string | null>(null)

  async function useMyLocation() {
    setLocMsg('Getting location…')
    try {
      const loc = await getDeviceLocation()
      setOrigin({ label: 'Current location', ...loc })
      setLocMsg(`Using your location (${loc.lat.toFixed(3)}, ${loc.lng.toFixed(3)}).`)
    } catch (e) {
      setLocMsg((e as Error).message)
    }
  }

  return (
    <form
      className="panel setup"
      onSubmit={(e) => {
        e.preventDefault()
        onStart(mode, origin, destination, { ...initial, battery_pct: battery })
      }}
    >
      <h2>Plan the drive</h2>
      <label>
        Start
        <div className="row">
          <PlaceInput value={origin} onChange={setOrigin} enabled={config.live_available} placeholder="City or address" required />
          <button type="button" className="btn" onClick={useMyLocation}>
            Use my location
          </button>
        </div>
      </label>
      {locMsg && <p className="muted small">{locMsg}</p>}
      <label>
        Destination
        <PlaceInput value={destination} onChange={setDestination} enabled={config.live_available} placeholder="e.g. Orlando, FL" required />
      </label>
      <label>
        Dashboard battery: <b>{battery}%</b>
        <input type="range" min={1} max={100} value={battery} onChange={(e) => setBattery(Number(e.target.value))} />
      </label>
      <fieldset className="mode-pick">
        <legend>Data</legend>
        <label>
          <input type="radio" checked={mode === 'demo'} onChange={() => setMode('demo')} /> Demo (fixture data, no keys)
        </label>
        <label className={config.live_available ? '' : 'disabled'}>
          <input type="radio" checked={mode === 'live'} disabled={!config.live_available} onChange={() => setMode('live')} /> Live (OpenRouteService + AFDC, free)
          {!config.live_available && <small> — add a free ORS_API_KEY on the server</small>}
        </label>
      </fieldset>
      {error && <p className="error">{error}</p>}
      <div className="row">
        <button className="btn primary big" disabled={!!busy}>
          {busy ?? 'Plan route'}
        </button>
        {onCancel && (
          <button type="button" className="btn" onClick={onCancel}>
            Cancel
          </button>
        )}
      </div>
    </form>
  )
}

function Controls({
  part,
  trip,
  plan,
  settings,
  setSettings,
  position,
  setPosition,
  busy,
  onRefresh,
}: {
  part: 'top' | 'bottom'
  trip: Trip
  plan: Plan
  settings: PlanSettings
  setSettings: (s: PlanSettings) => void
  position: PositionInput
  setPosition: (p: PositionInput) => void
  busy: string | null
  onRefresh: (pos: PositionInput) => void
}) {
  const [locMsg, setLocMsg] = useState<string | null>(null)
  const [typed, setTyped] = useState('')
  const routeMiles = Math.round(trip.route.distance_m / 1609.344)
  const drivenMiles = Math.round((position.offset_m ?? plan.position.offset_m) / 1609.344)
  const bump = (d: number) => setSettings({ ...settings, battery_pct: Math.max(0, Math.min(100, settings.battery_pct + d)) })

  async function refreshHere() {
    setLocMsg('Getting location…')
    try {
      const loc = await getDeviceLocation()
      setLocMsg(null)
      setPosition(loc)
      onRefresh(loc)
    } catch (e) {
      setLocMsg(`${(e as Error).message} ${trip.mode === 'demo' ? 'Or use the demo slider.' : ''}`)
    }
  }

  if (part === 'top') {
    return (
    <section className="panel controls">
      <div className="battery">
        <span className="muted small">Dashboard battery</span>
        <div className="battery-row">
          <button className="btn round" onClick={() => bump(-5)} aria-label="minus 5 percent">
            −5
          </button>
          <button className="btn round" onClick={() => bump(-1)} aria-label="minus 1 percent">
            −1
          </button>
          <output className="battery-value">{settings.battery_pct}%</output>
          <button className="btn round" onClick={() => bump(1)} aria-label="plus 1 percent">
            +1
          </button>
          <button className="btn round" onClick={() => bump(5)} aria-label="plus 5 percent">
            +5
          </button>
        </div>
      </div>
      <div className="row wrap">
        <button className="btn primary big" disabled={!!busy} onClick={refreshHere}>
          {busy ?? 'Refresh from our location'}
        </button>
        <button className="btn" disabled={!!busy} onClick={() => onRefresh(position)}>
          Update battery only
        </button>
      </div>
      {locMsg && <p className="muted small">{locMsg}</p>}
    </section>
    )
  }

  return (
    <section className="panel controls">
      <h2>Where are we?</h2>
      {trip.mode === 'live' ? (
        <form
          className="row"
          onSubmit={(e) => {
            e.preventDefault()
            if (!typed.trim()) return
            const p = { location_label: typed.trim() }
            setPosition(p)
            onRefresh(p)
          }}
        >
          <input value={typed} onChange={(e) => setTyped(e.target.value)} placeholder="Or type where you are (e.g. Exit 98, Dunn NC)" />
          <button className="btn" disabled={!!busy}>
            Go
          </button>
        </form>
      ) : (
        <label className="small">
          Demo: simulate progress — {drivenMiles} of {routeMiles} mi driven
          <input
            type="range"
            min={0}
            max={trip.route.distance_m}
            step={1609}
            value={position.offset_m ?? plan.position.offset_m}
            onChange={(e) => setPosition({ offset_m: Number(e.target.value) })}
            onMouseUp={(e) => onRefresh({ offset_m: Number(e.currentTarget.value) })}
            onTouchEnd={(e) => onRefresh({ offset_m: Number(e.currentTarget.value) })}
            onKeyUp={(e) => onRefresh({ offset_m: Number(e.currentTarget.value) })}
          />
        </label>
      )}
      <details className="settings">
        <summary>Car &amp; safety assumptions</summary>
        <div className="settings-grid">
          <NumberField label="Working highway range (mi, 100% battery)" value={settings.range_miles} min={50} max={400}
            onChange={(v) => setSettings({ ...settings, range_miles: v })} />
          <NumberField label="Planned arrival reserve (%)" value={settings.reserve_pct} min={0} max={60}
            onChange={(v) => setSettings({ ...settings, reserve_pct: v })} />
          <NumberField label="Backup arrival floor (%)" value={settings.backup_floor_pct} min={0} max={60}
            onChange={(v) => setSettings({ ...settings, backup_floor_pct: v })} />
        </div>
        <p className="muted small">
          ≈ {(100 / settings.range_miles).toFixed(2)}% per mile. EPA reference is 205 mi; highway speed and cold weather usually mean less. Press “Update battery only” to re-plan.
        </p>
      </details>
      <p className="muted small">
        Position: {positionLabel(plan.position.source)} · {plan.destination.miles_remaining} mi to go · destination:{' '}
        {plan.destination.reachable_with_reserve
          ? `${Math.round(plan.destination.arrival_pct)}% if no charging (est.)`
          : plan.destination.arrival_pct > 0
            ? `${Math.round(plan.destination.arrival_pct)}% without charging — below reserve (est.)`
            : 'not reachable without charging'}
      </p>
      {plan.notices.map((n) => (
        <p key={n} className="notice small">
          {n}
        </p>
      ))}
    </section>
  )
}

function NumberField({ label, value, min, max, onChange }: { label: string; value: number; min: number; max: number; onChange: (v: number) => void }) {
  return (
    <label className="small">
      {label}
      <input
        type="number"
        inputMode="numeric"
        min={min}
        max={max}
        value={value}
        onChange={(e) => {
          const v = Number(e.target.value)
          if (!Number.isNaN(v)) onChange(Math.max(min, Math.min(max, v)))
        }}
      />
    </label>
  )
}

function positionLabel(source: string) {
  return (
    {
      device: 'from your location',
      trip_origin: 'trip start',
      simulated: 'simulated (demo)',
      snapped: 'snapped to route',
      rerouted: 're-routed from your location',
    }[source] ?? source
  )
}

function Decision({ plan }: { plan: Plan }) {
  return (
    <section className="decision">
      <h2 className="headline">{plan.headline}</h2>
      {plan.primary && <StationCard s={plan.primary} role="primary" defaultOpen />}
      {plan.backup_status === 'none' && plan.primary && (
        <p className="alert">
          <b>No reachable backup</b> under current assumptions: if {plan.primary.name} is full or broken, no other compatible station is within{' '}
          {plan.inputs.backup_floor_pct}% of reach without charging there. Consider charging earlier, a lower reserve, or a Level 2 stop.
        </p>
      )}
      {plan.backup_status === 'same_site_only' && <p className="alert">Only backup is at the same site as the next stop — a site-wide outage would take out both.</p>}
      {plan.backup && <StationCard s={plan.backup} role="backup" />}
      {plan.notes.length > 0 && (
        <ul className="notes">
          {plan.notes.map((n) => (
            <li key={n}>{n}</li>
          ))}
        </ul>
      )}
    </section>
  )
}

function Details({ trip, plan, config }: { trip: Trip; plan: Plan; config: AppConfig }) {
  const [tab, setTab] = useState<Tab>('dc')
  return (
    <section className="panel details">
      <nav className="tabs" role="tablist">
        {(
          [
            ['dc', `DC fast (${plan.dc_stations.length})`],
            ['l2', `Level 2 (${plan.l2_stations.length})`],
            ['map', 'Map'],
            ['assumptions', 'Assumptions'],
          ] as [Tab, string][]
        ).map(([k, label]) => (
          <button key={k} role="tab" aria-selected={tab === k} className={tab === k ? 'tab active' : 'tab'} onClick={() => setTab(k)}>
            {label}
          </button>
        ))}
      </nav>
      {tab === 'dc' && (
        <div className="list">
          <p className="muted small">Compatible CCS1 DC fast chargers ahead, in route order. Tap a station for details.</p>
          {plan.dc_stations.map((s, i) => (
            <StationCard key={s.id} s={s} rank={i + 1} role={s.id === plan.primary?.id ? 'primary' : s.id === plan.backup?.id ? 'backup' : undefined} />
          ))}
        </div>
      )}
      {tab === 'l2' && (
        <div className="list">
          <p className="muted small">J1772 Level 2 — slow (hours, not minutes). Useful for overnight or long meal stops. Not used for next/backup picks.</p>
          {plan.l2_stations.map((s, i) => (
            <StationCard key={s.id} s={s} rank={i + 1} />
          ))}
        </div>
      )}
      {tab === 'map' && <RouteMap trip={trip} plan={plan} />}
      {tab === 'assumptions' && <Assumptions trip={trip} plan={plan} config={config} />}
    </section>
  )
}

function Assumptions({ trip, plan, config }: { trip: Trip; plan: Plan; config: AppConfig }) {
  const v = config.vehicle
  return (
    <div className="assumptions small">
      <p>
        <b>Battery use is estimated from driving distance only</b>: % used = miles ÷ working range × 100. Weather, speed, elevation, and HVAC aren't modeled
        beyond your working-range setting (edit it under “Car &amp; safety assumptions” above).
      </p>
      <AssumptionEditor plan={plan} />
      <ul>
        <li>
          EPA full-battery reference: {v.epa_range_miles} mi. Default working highway range: {v.default_working_range_miles} mi.
        </li>
        <li>Vehicle DC charging cap: {v.max_dc_kw} kW. Higher-rated chargers are ranked as {v.max_dc_kw} kW.</li>
        <li>Default results: public CCS1 DC fast chargers. NACS-only sites are left out. J1772 Level 2 is listed separately.</li>
        <li>
          Next stop must leave ≥{plan.inputs.reserve_pct}% on arrival. Preferred window: arriving with {plan.inputs.reserve_pct}–
          {plan.inputs.reserve_pct + config.planner.charge_window_pct}%; earlier stops are used only when needed for a backup.
        </li>
        <li>
          Backup check: drive to the next stop, gain <b>zero</b> charge, then drive on to the backup; must arrive with ≥{plan.inputs.backup_floor_pct}%. Different
          sites (&gt;{config.planner.site_radius_m} m apart) are preferred.
        </li>
        <li>Ranking: added driving minutes, compatible port count, and speed up to the car's cap. {trip.mode === 'live' ? 'Live port availability isn\'t available from the free data sources, so check the network\'s app before committing.' : 'Demo availability is made up.'}</li>
        <li>Unknown hours, access, payment, and wait times are shown as unknown.</li>
      </ul>
      <p className="muted">
        Route: {trip.route.source}. {trip.mode === 'live' ? `Stations: AFDC (U.S. DOE), AFDC key: ${config.afdc_key}. Backup distances measured with OpenRouteService.` : 'Stations: demo fixtures.'}
      </p>
      {trip.warnings.map((w) => (
        <p key={w} className="notice">
          {w}
        </p>
      ))}
    </div>
  )
}

function AssumptionEditor({ plan }: { plan: Plan }) {
  return (
    <p className="muted">
      Current: working range {plan.inputs.range_miles} mi · reserve {plan.inputs.reserve_pct}% · backup floor {plan.inputs.backup_floor_pct}% · battery {plan.inputs.battery_pct}%
    </p>
  )
}
