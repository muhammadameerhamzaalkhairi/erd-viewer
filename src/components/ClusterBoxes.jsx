import { memo } from 'react'
import { useViewportStore, ViewportPortal } from '@xyflow/react'
import { useViewStore } from '../store/useViewStore.js'
import { boundingBox, BOX_PADDING } from '../utils/clusterLayout.js'
import { activeItem } from '../utils/highlight.js'

// The label keeps a readable size on screen however far out the view is.
const labelSize = (state) => Math.round(Math.min(40, Math.max(12, 12 / state.transform[2])))

/** A thin frame and a name behind each module's cards. It follows dragged cards. */
function ClusterBoxes({ clusters, nodes }) {
  const size = useViewportStore(labelSize)
  const item = useViewStore(activeItem)
  const byId = new Map(nodes.map((node) => [node.id, node]))

  return (
    <ViewportPortal>
      {clusters.map((cluster) => {
        const members = cluster.tables.map((id) => byId.get(id)).filter(Boolean)
        if (!members.length) return null
        const box = boundingBox(members.map((node) => ({ ...node.position, width: node.width, height: node.height })))
        const dim = item?.dim && !cluster.tables.some((id) => item.roles[id])
        return (
          <div
            key={cluster.id}
            className={dim ? 'cluster-box is-dim' : 'cluster-box'}
            style={{
              // Kept one pixel wide on screen, like the lines.
              borderWidth: size / 12,
              left: box.x - BOX_PADDING.side,
              top: box.y - BOX_PADDING.top,
              width: box.width + BOX_PADDING.side * 2,
              height: box.height + BOX_PADDING.top + BOX_PADDING.bottom,
            }}
          >
            <span style={{ fontSize: size }}>{cluster.name}</span>
          </div>
        )
      })}
    </ViewportPortal>
  )
}

export default memo(ClusterBoxes)
