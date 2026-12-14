// Runs ELK in a web worker so the page stays responsive during layout. The
// worker is created from the source text, which also works from file://.
import ELK from 'elkjs/lib/elk-api.js'
import workerSource from 'elkjs/lib/elk-worker.min.js?raw'

export function createElk() {
  const url = URL.createObjectURL(new Blob([workerSource], { type: 'text/javascript' }))
  const elk = new ELK({ workerFactory: () => new Worker(url) })
  return {
    layout: (graph) => elk.layout(graph),
    dispose: () => {
      elk.terminateWorker()
      URL.revokeObjectURL(url)
    },
  }
}
