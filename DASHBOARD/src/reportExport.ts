export type ExportCell = string | number | null | undefined
export type Report = {
  title: string
  columns: readonly string[]
  rows: readonly (readonly ExportCell[])[]
}
export function toCsv(report: Report) {
  function quote(cell: ExportCell) {
    let value = String(cell ?? '')
    // Keep spreadsheet applications from interpreting user-supplied text as formulas.
    if (typeof cell === 'string' && (/^[\s\p{Cf}]*[=+\-@＝＋－＠]/u.test(value) || /^[\t\r\n]/.test(value))) value = "'" + value
    return '"' + value.replaceAll('"', '""') + '"'
  }
  return '\uFEFF' + [report.columns, ...report.rows].map(row => row.map(quote).join(',')).join('\r\n') + '\r\n'
}
export function downloadCsv(report: Report, demo: boolean) {
  const url = URL.createObjectURL(new Blob([toCsv(report)], { type: 'text/csv;charset=utf-8' }))
  const a = document.createElement('a')
  a.href = url
  a.download = 'autocare-' + report.title.toLowerCase().replace(/[^a-z0-9]+/g, '-') + (demo ? '-demo' : '') + '.csv'
  document.body.append(a)
  try { a.click() } finally {
    a.remove()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  }
}
export function printReport(report: Report, demo: boolean) {
  const frame = document.createElement('iframe')
  frame.title = 'Printable AutoCare report'
  frame.style.cssText = 'position:fixed;width:1px;height:1px;opacity:0;pointer-events:none;border:0'
  frame.setAttribute('aria-hidden', 'true')
  document.body.append(frame)
  try {
    const win = frame.contentWindow
    const doc = frame.contentDocument
    if (!win || !doc || typeof win.print !== 'function') throw new Error('Print is unavailable.')
    doc.title = 'AutoCare - ' + report.title + (demo ? ' (Demo)' : '')
    doc.documentElement.lang = 'en'
    const style = doc.createElement('style')
    style.textContent = '@page{size:A4 landscape;margin:13mm}body{font:11pt system-ui,sans-serif;color:#0a2540}h1{font-size:21pt;margin:0 0 8px}p{margin:0 0 18px}table{border-collapse:collapse;width:100%}thead{display:table-header-group}tr{break-inside:avoid}th,td{border:1px solid #b6c5d6;padding:6px;text-align:start;overflow-wrap:anywhere;white-space:pre-wrap}th{background:#f3f6fa}'
    doc.head.append(style)
    const heading = doc.createElement('h1')
    heading.textContent = doc.title
    const caption = doc.createElement('p')
    caption.textContent = report.rows.length + ' rows'
    const table = doc.createElement('table')
    const thead = table.createTHead().insertRow()
    for (const column of report.columns) {
      const th = doc.createElement('th')
      th.scope = 'col'
      th.textContent = column
      thead.append(th)
    }
    const tbody = table.createTBody()
    for (const values of report.rows) {
      const row = tbody.insertRow()
      for (const value of values) {
        const cell = row.insertCell()
        cell.dir = 'auto'
        cell.textContent = String(value ?? '')
      }
    }
    doc.body.append(heading, caption, table)
    win.addEventListener('afterprint', () => frame.remove(), { once: true })
    win.focus()
    win.print()
  } catch (error) {
    frame.remove()
    throw error
  }
}
