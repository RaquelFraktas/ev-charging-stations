import type { AppConfig, AskResult, Mode, Plan, PlanSettings, Trip } from './types'

async function request<T>(path: string, body?: unknown): Promise<T> {
  const res = await fetch(path, {
    method: body === undefined ? 'GET' : 'POST',
    headers: body === undefined ? {} : { 'Content-Type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  })
  const data = await res.json().catch(() => ({}))
  if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`)
  return data as T
}

export interface PlacePoint {
  label: string
  lat?: number
  lng?: number
}

export interface PositionInput {
  lat?: number
  lng?: number
  offset_m?: number
  location_label?: string
}

export interface PlaceSuggestion {
  label: string
  lat: number
  lng: number
}

export async function searchPlaces(q: string, signal?: AbortSignal): Promise<PlaceSuggestion[]> {
  const res = await fetch(`/api/places?${new URLSearchParams({ q })}`, { signal })
  if (!res.ok) return []
  const data = await res.json().catch(() => ({}))
  return Array.isArray(data.places) ? data.places : []
}

export const api = {
  config: () => request<AppConfig>('/api/config'),
  createTrip: (mode: Mode, origin: PlacePoint, destination: PlacePoint) =>
    request<Trip>('/api/trips', { mode, origin, destination }),
  plan: (tripId: string, settings: PlanSettings, position: PositionInput) =>
    request<{ trip: Trip; plan: Plan }>(`/api/trips/${tripId}/plan`, { ...settings, ...position }),
  ask: (tripId: string, question: string, settings: PlanSettings, position: PositionInput) =>
    request<AskResult>(`/api/trips/${tripId}/ask`, { question, ...settings, ...position }),
}

export function getDeviceLocation(): Promise<{ lat: number; lng: number }> {
  return new Promise((resolve, reject) => {
    if (!('geolocation' in navigator)) return reject(new Error('This browser has no location support.'))
    navigator.geolocation.getCurrentPosition(
      (p) => resolve({ lat: p.coords.latitude, lng: p.coords.longitude }),
      (err) =>
        reject(
          new Error(
            err.code === err.PERMISSION_DENIED
              ? 'Location permission denied. Type a place instead.'
              : 'Could not get your location. Type a place instead.',
          ),
        ),
      { enableHighAccuracy: false, timeout: 12000, maximumAge: 60000 },
    )
  })
}
