import { useState } from 'react'
import { useApp } from './ui'
import { downloadCsv, printReport, type Report } from './reportExport'

export default function ReportActions({ report }: { report: Report }) {
  const { demo, valid } = useApp()
  const [message, setMessage] = useState('')
  function run(action: typeof downloadCsv) {
    if (!valid() || !report.rows.length) return
    setMessage('')
    try { action(report, demo) } catch {
      setMessage(action === printReport ? 'PDF preview could not open. Try downloading CSV instead.' : 'CSV download could not start. Try again.')
    }
  }
  return (
    <div className="report-tools" role="group" aria-label={report.title + ' export'}>
      <span>{report.rows.length} {report.rows.length === 1 ? 'row' : 'rows'} to export</span>
      <button className="link" type="button" disabled={!report.rows.length} onClick={() => run(downloadCsv)}>Download CSV</button>
      <button className="link" type="button" disabled={!report.rows.length} onClick={() => run(printReport)} title="Choose Save as PDF in the print dialog">Save as PDF</button>
      {message && <span role="alert">{message}</span>}
    </div>
  )
}
