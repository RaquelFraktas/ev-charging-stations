import { useMemo } from 'react'
import { CircleMarker, MapContainer, Polyline, TileLayer, Tooltip } from 'react-leaflet'
import polyline from '@mapbox/polyline'
import type { Plan, Trip } from '../types'

export function RouteMap({ trip, plan }: { trip: Trip; plan: Plan }) {
  const points = useMemo(() => polyline.decode(trip.route.encoded_polyline) as [number, number][], [trip.route.encoded_polyline])
  const bounds = useMemo(() => {
    const lats = points.map((p) => p[0])
    const lngs = points.map((p) => p[1])
    return [
      [Math.min(...lats), Math.min(...lngs)],
      [Math.max(...lats), Math.max(...lngs)],
    ] as [[number, number], [number, number]]
  }, [points])

  const primaryId = plan.primary?.id
  const backupId = plan.backup?.id

  return (
    <div className="map-wrap">
      <MapContainer bounds={bounds} scrollWheelZoom={false} className="map">
        <TileLayer
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
          url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
        />
        <Polyline positions={points} pathOptions={{ color: '#0f766e', weight: 4 }} />
        {plan.l2_stations.map((s) => (
          <CircleMarker key={s.id} center={[s.lat, s.lng]} radius={4} pathOptions={{ color: '#7c3aed', fillOpacity: 0.6 }}>
            <Tooltip>L2 · {s.name}</Tooltip>
          </CircleMarker>
        ))}
        {plan.dc_stations.map((s) => {
          const color = s.id === primaryId ? '#16a34a' : s.id === backupId ? '#d97706' : s.eligible && s.leg.reachable ? '#2563eb' : '#9ca3af'
          const big = s.id === primaryId || s.id === backupId
          return (
            <CircleMarker key={s.id} center={[s.lat, s.lng]} radius={big ? 10 : 6} pathOptions={{ color, fillColor: color, fillOpacity: 0.85 }}>
              <Tooltip>
                {s.id === primaryId ? 'NEXT: ' : s.id === backupId ? 'BACKUP: ' : ''}
                {s.name} · {s.leg.miles_from_here} mi · ~{Math.round(s.leg.arrival_pct)}% (est.)
              </Tooltip>
            </CircleMarker>
          )
        })}
        <CircleMarker center={[plan.position.lat, plan.position.lng]} radius={8} pathOptions={{ color: '#111827', fillColor: '#fff', fillOpacity: 1, weight: 3 }}>
          <Tooltip permanent direction="top">
            You
          </Tooltip>
        </CircleMarker>
      </MapContainer>
      <p className="legend">
        <span className="dot" style={{ background: '#16a34a' }} /> next stop <span className="dot" style={{ background: '#d97706' }} /> backup{' '}
        <span className="dot" style={{ background: '#2563eb' }} /> reachable DC <span className="dot" style={{ background: '#9ca3af' }} /> out of range / not recommended{' '}
        <span className="dot" style={{ background: '#7c3aed' }} /> Level 2
      </p>
    </div>
  )
}
