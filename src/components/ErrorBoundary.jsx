import { Component } from 'react'
import StatusScreen from './StatusScreen.jsx'

/** Shows what went wrong instead of leaving a black page. */
export default class ErrorBoundary extends Component {
  state = { error: null }

  static getDerivedStateFromError(error) {
    return { error }
  }

  render() {
    const { error } = this.state
    if (!error) return this.props.children
    return <StatusScreen title="The diagram could not be shown" detail={`${error.message}. Reload the page, or regenerate the data with:`} command="npm run parse" />
  }
}
