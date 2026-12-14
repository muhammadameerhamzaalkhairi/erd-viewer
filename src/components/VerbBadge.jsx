// Verbs differ by fill and border, not colour: the palette stays neutral.
export default function VerbBadge({ verb }) {
  return <span className={`verb verb-${verb.toLowerCase()}`}>{verb === 'DELETE' ? 'DEL' : verb}</span>
}
