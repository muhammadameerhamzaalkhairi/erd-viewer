/** True when a key press belongs to a text field or an open dialog, not to the app. */
export const isTyping = (event) =>
  !!event.target.closest?.('input, textarea, select, [contenteditable="true"]') || !!document.querySelector('dialog[open]')
