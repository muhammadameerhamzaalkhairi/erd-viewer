// Runs ELK in a web worker so the page stays responsive during layout. The
// worker is created from the source text, which also works from file://.
import ELK from 'elkjs/lib/elk-api.js'
import workerSource from 'elkjs/lib/elk-worker.min.js?raw'

let elk

/** One worker for the page: the first layout and every focus view share it. */
export function getElk() {
  if (!elk) {
    const url = URL.createObjectURL(new Blob([workerSource], { type: 'text/javascript' }))
    elk = new ELK({ workerFactory: () => new Worker(url) })
  }
  return elk
}
