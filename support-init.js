const widget = document.querySelector('#support')

async function showSupport() {
  const response = await fetch('/support-api/status', {
    cache: 'no-store',
    signal: AbortSignal.timeout(6000)
  })
  if (!response.ok || !(await response.json()).available) return

  const { mountSupport } = await import('./support-widget.js')
  mountSupport(widget)
}

showSupport().catch(() => {
  // The radio and the rest of the site remain available if support is offline.
})
