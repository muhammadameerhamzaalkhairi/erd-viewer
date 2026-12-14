/** Full-page message for loading, empty and error states. */
export default function StatusScreen({ title, detail, command, busy = false }) {
  return (
    <div className="status" role={busy ? 'status' : 'alert'}>
      <h1>{title}</h1>
      {detail && <p>{detail}</p>}
      {command && <code>{command}</code>}
    </div>
  )
}
