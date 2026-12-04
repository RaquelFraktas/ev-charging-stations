import { useState } from 'react'
import type { AskResult } from '../types'
import { StationCard } from './StationCard'

interface Props {
  onAsk: (question: string) => Promise<AskResult>
}

export function AskBox({ onAsk }: Props) {
  const [question, setQuestion] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [result, setResult] = useState<AskResult | null>(null)

  async function submit(e: React.FormEvent) {
    e.preventDefault()
    if (!question.trim()) return
    setBusy(true)
    setError(null)
    try {
      setResult(await onAsk(question.trim()))
    } catch (err) {
      setError((err as Error).message)
    } finally {
      setBusy(false)
    }
  }

  return (
    <section className="panel ask">
      <h2>Ask about our next stop</h2>
      <form onSubmit={submit}>
        <textarea
          rows={2}
          maxLength={500}
          value={question}
          onChange={(e) => setQuestion(e.target.value)}
          placeholder="e.g. Find a fast stop with bathrooms and card payment if possible."
        />
        <button className="btn primary" disabled={busy}>
          {busy ? 'Thinking…' : 'Ask'}
        </button>
      </form>
      <p className="muted small">
        AI explains the planner's results. Reachability, connectors, and station facts come from the planner and data sources, not the AI.
      </p>
      {error && <p className="error">{error}</p>}
      {result && (
        <div className="ask-result">
          <p className="explanation">{result.explanation}</p>
          {result.unverified.length > 0 && (
            <p className="warn small">
              <b>Couldn't verify:</b> {result.unverified.join('; ')}
            </p>
          )}
          {result.primary && <StationCard s={result.primary} role="primary" />}
          {result.backup ? (
            <StationCard s={result.backup} role="backup" />
          ) : (
            <p className="alert">No reachable backup under current assumptions for this pick.</p>
          )}
          {result.alternatives.length > 0 && <h3>Other options that fit</h3>}
          {result.alternatives.map((s) => (
            <StationCard key={s.id} s={s} role="alt" />
          ))}
          <p className="muted small">Model: {result.model}</p>
        </div>
      )}
    </section>
  )
}
