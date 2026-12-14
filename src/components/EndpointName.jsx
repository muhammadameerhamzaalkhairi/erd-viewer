// An endpoint on one line, the same wherever it is listed.
import VerbBadge from './VerbBadge.jsx'

export default function EndpointName({ item }) {
  return (
    <>
      {item.verb ? <VerbBadge verb={item.verb} /> : <span className="verb">JOB</span>}
      <span className="route">
        <bdi>{item.route ?? item.label}</bdi>
      </span>
    </>
  )
}
