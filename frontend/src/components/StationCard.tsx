import { useState } from 'react'
import type { StationView } from '../types'

function timeAgo(iso: string | null): string | null {
  if (!iso) return null
  const t = new Date(iso)
  if (Number.isNaN(t.getTime())) return null
  const mins = Math.round((Date.now() - t.getTime()) / 60000)
  const clock = t.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })
  if (mins < 1) return `${clock} (just now)`
  if (mins < 120) return `${clock} (${mins} min ago)`
  return t.toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })
}

function yesNo(v: boolean | null | undefined, yes: string, no: string): string | null {
  if (v === true) return yes
  if (v === false) return no
  return null
}

function paymentLines(s: StationView): string[] {
  const p = s.payment
  const lines: string[] = []
  const flags = [
    yesNo(p.accepts_credit, 'credit cards accepted', 'no credit cards'),
    yesNo(p.accepts_debit, 'debit accepted', 'no debit'),
    yesNo(p.accepts_nfc, 'tap/contactless accepted', 'no contactless'),
    p.cash_only ? 'cash only' : null,
  ].filter(Boolean)
  if (flags.length) lines.push(flags.join(' · '))
  if (p.cards?.length) lines.push(`Listed payment: ${p.cards.join(', ')}`)
  if (p.pricing) lines.push(`Pricing (as listed): “${p.pricing}”`)
  if (p.instructions) lines.push(`Operator instructions: “${p.instructions}”`)
  return lines
}

export function AvailabilityBadge({ s }: { s: StationView }) {
  const a = s.availability
  const asOf = timeAgo(a.as_of)
  return (
    <span className={`badge avail-${a.status}`} title={a.source ? `Source: ${a.source}` : undefined}>
      {a.label}
      {a.detail ? ` · ${a.detail}` : ''}
      {asOf ? ` · checked ${asOf}` : ''}
    </span>
  )
}

interface Props {
  s: StationView
  role?: 'primary' | 'backup' | 'alt'
  defaultOpen?: boolean
  rank?: number
}

export function StationCard({ s, role, defaultOpen = false, rank }: Props) {
  const [open, setOpen] = useState(defaultOpen)
  const c = s.compatible
  const kw = c.max_kw ? `${Math.round(c.max_kw)} kW rated${c.effective_kw && c.max_kw > c.effective_kw ? ` (car takes ${c.effective_kw})` : ''}` : 'power not listed'
  const extra = s.leg.extra_minutes < 1 ? 'on route' : `+${Math.round(s.leg.extra_minutes)} min detour`
  const statusBad = s.station_status.code !== 'operational' && s.station_status.code !== 'unknown'
  const payment = paymentLines(s)

  return (
    <article className={`station ${role ?? ''} ${s.eligible ? '' : 'ineligible'} ${s.leg.reachable ? '' : 'unreachable'}`}>
      <button className="station-head" onClick={() => setOpen(!open)} aria-expanded={open}>
        <div className="station-title">
          {role === 'primary' && <span className="role-tag primary">Next stop</span>}
          {role === 'backup' && <span className="role-tag backup">Backup</span>}
          {rank !== undefined && <span className="rank">{rank}</span>}
          <strong>{s.name}</strong>
          <span className="muted">{s.network ?? 'Network not listed'}</span>
        </div>
        <div className="station-facts">
          <span>
            <b>{s.leg.miles_from_here} mi</b> · ~{s.leg.minutes_from_here} min
          </span>
          <span>{extra}</span>
          <span className={s.leg.reachable ? '' : 'warn-text'}>
            {s.leg.arrival_pct > 0 ? (
              <>
                arrive ~{Math.round(s.leg.arrival_pct)}% <small>(est.{s.leg.reachable ? '' : ', below reserve'})</small>
              </>
            ) : (
              'out of range on current charge'
            )}
          </span>
        </div>
        <div className="station-facts">
          <span>
            {c.connector} · {c.ports} port{c.ports === 1 ? '' : 's'}
            {c.ports_exact ? '' : ' (est.)'}
          </span>
          <span>{kw}</span>
        </div>
        <AvailabilityBadge s={s} />
        {statusBad && <span className="badge avail-out_of_service">Station: {s.station_status.label}</span>}
        {!s.eligible && s.ineligible_reason && <span className="badge neutral">Not recommended: {s.ineligible_reason}</span>}
        {s.reason && <p className="reason">{s.reason}</p>}
        {s.via_primary && (
          <p className="reason">
            If the next stop fails: {s.via_primary.miles} mi {s.via_primary.direction} (~{s.via_primary.minutes} min), arriving ~
            {Math.round(s.via_primary.arrival_pct)}% with no charge gained <small>(est.{s.via_primary.method === 'measured' ? ', measured road distance' : ', along-route estimate'})</small>
            {s.same_site ? ' — same site as the next stop.' : ''}
          </p>
        )}
      </button>

      {open && (
        <div className="station-body">
          <dl>
            <dt>Address</dt>
            <dd>{s.address ?? 'Unknown'}</dd>
            <dt>Status</dt>
            <dd>
              {s.station_status.label}
              {s.station_status.source ? <small> · {s.station_status.source}</small> : null}
            </dd>
            <dt>Access</dt>
            <dd>
              {s.access.public === true ? 'Public' : s.access.public === false ? 'Not public' : 'Unknown'}
              {s.access.restricted ? ` · Restricted${s.access.detail ? `: ${s.access.detail}` : ''}` : s.access.detail ? ` · ${s.access.detail}` : ''}
              {s.access.source ? <small> · {s.access.source}</small> : null}
            </dd>
            <dt>Hours</dt>
            <dd>
              {s.hours.text ? `“${s.hours.text}”` : 'Unknown'}
              {s.hours.open_now != null ? ` · ${s.hours.open_now ? 'open now' : 'closed now'}` : ''}
              {s.hours.source ? <small> · {s.hours.source}</small> : null}
            </dd>
            <dt>Payment</dt>
            <dd>
              {payment.length ? payment.map((l) => <div key={l}>{l}</div>) : 'Unknown'}
              {s.payment.source ? <small>{s.payment.source}</small> : null}
            </dd>
            <dt>Restroom</dt>
            <dd>{s.amenities.restroom === true ? 'Yes (listed)' : s.amenities.restroom === false ? 'No (listed)' : 'Unknown'}</dd>
            <dt>Wait time</dt>
            <dd>Unknown</dd>
            <dt>All connectors</dt>
            <dd>
              {s.connectors.length
                ? s.connectors.map((x) => `${x.type} ×${x.count}${x.max_kw ? ` @ ${Math.round(x.max_kw)} kW` : ''}`).join(', ')
                : 'Not listed'}
            </dd>
            <dt>Detour estimate</dt>
            <dd>
              {s.leg.extra_miles} mi round trip off route <small>({s.route.method.replace(/_/g, ' ')})</small>
            </dd>
            <dt>Sources</dt>
            <dd>
              {s.sources.map((src) => (
                <div key={`${src.name}-${src.id}`}>
                  {src.url ? (
                    <a href={src.url} target="_blank" rel="noreferrer">
                      {src.name}
                    </a>
                  ) : (
                    src.name
                  )}
                  {src.as_of ? <small> · updated {timeAgo(src.as_of)}</small> : null}
                  {src.last_confirmed ? <small> · confirmed {src.last_confirmed}</small> : null}
                </div>
              ))}
            </dd>
          </dl>
          <div className="links">
            <a className="btn primary" href={s.directions_url} target="_blank" rel="noreferrer">
              Directions
            </a>
            {s.links.operator && (
              <a className="btn" href={s.links.operator} target="_blank" rel="noreferrer">
                Operator site
              </a>
            )}
            {s.links.plugshare && (
              <a className="btn" href={s.links.plugshare} target="_blank" rel="noreferrer">
                PlugShare
              </a>
            )}
          </div>
        </div>
      )}
    </article>
  )
}
