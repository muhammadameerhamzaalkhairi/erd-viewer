import { useEffect, useState } from 'react'
import { Check, Copy } from 'lucide-react'
import { copyText } from '../utils/copyText.js'

export default function CopyButton({ text, label }) {
  const [result, setResult] = useState(null)

  useEffect(() => {
    if (!result) return
    const timer = setTimeout(() => setResult(null), 1500)
    return () => clearTimeout(timer)
  }, [result])

  const Icon = result === 'Copied' ? Check : Copy
  return (
    <button type="button" className="button" onClick={async () => setResult((await copyText(text)) ? 'Copied' : 'Copy failed')}>
      <Icon size={14} strokeWidth={1.75} aria-hidden="true" />
      <span aria-live="polite">{result ?? label}</span>
    </button>
  )
}
