import { useEffect, useId, useRef, useState } from 'react'
import { searchPlaces, type PlacePoint, type PlaceSuggestion } from '../api'

const MIN_CHARS = 3
const DEBOUNCE_MS = 250

// Text box with a dropdown of matching places. Typing clears any coordinates;
// picking a suggestion sets label + lat/lng so the server doesn't have to geocode it.
export function PlaceInput({
  value,
  onChange,
  enabled,
  placeholder,
  required,
}: {
  value: PlacePoint
  onChange: (p: PlacePoint) => void
  enabled: boolean
  placeholder?: string
  required?: boolean
}) {
  const [query, setQuery] = useState('') // only set by typing, so picking doesn't trigger a new search
  const [items, setItems] = useState<PlaceSuggestion[]>([])
  const [open, setOpen] = useState(false)
  const [active, setActive] = useState(-1)
  const listId = useId()
  const blurTimer = useRef<number | undefined>(undefined)

  useEffect(() => {
    const q = query.trim()
    if (!enabled || q.length < MIN_CHARS) {
      setItems([])
      return
    }
    const ctrl = new AbortController()
    const t = window.setTimeout(() => {
      searchPlaces(q, ctrl.signal)
        .then((found) => {
          setItems(found)
          setActive(-1)
        })
        .catch(() => {
          /* aborted or offline: keep typing works without suggestions */
        })
    }, DEBOUNCE_MS)
    return () => {
      window.clearTimeout(t)
      ctrl.abort()
    }
  }, [query, enabled])

  useEffect(() => () => window.clearTimeout(blurTimer.current), [])

  function pick(s: PlaceSuggestion) {
    onChange({ label: s.label, lat: s.lat, lng: s.lng })
    setQuery('')
    setItems([])
    setOpen(false)
  }

  const showList = open && items.length > 0

  return (
    <div className="place-input">
      <input
        value={value.label}
        placeholder={placeholder}
        required={required}
        autoComplete="off"
        role="combobox"
        aria-expanded={showList}
        aria-controls={listId}
        aria-autocomplete="list"
        aria-activedescendant={showList && active >= 0 ? `${listId}-${active}` : undefined}
        onChange={(e) => {
          onChange({ label: e.target.value })
          setQuery(e.target.value)
          setOpen(true)
        }}
        onFocus={() => setOpen(true)}
        onBlur={() => {
          blurTimer.current = window.setTimeout(() => setOpen(false), 120)
        }}
        onKeyDown={(e) => {
          if (!showList) return
          if (e.key === 'ArrowDown') {
            e.preventDefault()
            setActive((i) => (i + 1) % items.length)
          } else if (e.key === 'ArrowUp') {
            e.preventDefault()
            setActive((i) => (i <= 0 ? items.length - 1 : i - 1))
          } else if (e.key === 'Enter' && active >= 0) {
            e.preventDefault() // pick, don't submit the form
            pick(items[active])
          } else if (e.key === 'Escape') {
            setOpen(false)
          }
        }}
      />
      {showList && (
        <ul className="place-list" id={listId} role="listbox">
          {items.map((s, i) => (
            <li
              key={`${s.label}-${i}`}
              id={`${listId}-${i}`}
              role="option"
              aria-selected={i === active}
              className={i === active ? 'active' : undefined}
              // mousedown, not click: fires before the input blurs and closes the list
              onMouseDown={(e) => {
                e.preventDefault()
                pick(s)
              }}
              onMouseEnter={() => setActive(i)}
            >
              {s.label}
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
