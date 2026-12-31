import { expect, it, vi } from 'vitest'
import { toCsv, printReport } from '../src/reportExport'

it('exports spreadsheet-safe UTF-8 with quoted multi-line and numeric cells', () => {
  const report = { title: 'Orders', columns: ['Order', 'Name', 'Count'], rows: [
    ['SO-1', 'علي, "محمد"\nسطر آخر', 2],
    [' +formula', '\u200e=2+2', -1],
  ] }
  expect(toCsv(report)).toBe(
    '\uFEFF"Order","Name","Count"\r\n"SO-1","علي, ""محمد""\nسطر آخر","2"\r\n"' +
    "' +formula" + '","' + "'\u200e=2+2" + '","-1"\r\n',
  )
})
it('prints only the supplied rows with literal text and removes the preview after print', () => {
  const append = document.body.append.bind(document.body)
  const spy = vi.spyOn(document.body, 'append').mockImplementation((...nodes) => {
    append(...nodes)
    for (const node of nodes) if (node instanceof HTMLIFrameElement) {
      const win = node.contentWindow!
      vi.spyOn(win, 'focus').mockImplementation(() => {})
      vi.spyOn(win, 'print').mockImplementation(() => {
        const doc = node.contentDocument!
        expect(doc.title).toBe('AutoCare - Orders (Demo)')
        expect(doc.querySelector('td')?.textContent).toBe('<img> سيارة')
        expect(doc.querySelector('img')).toBeNull()
        win.dispatchEvent(new win.Event('afterprint'))
      })
    }
  })
  try {
    printReport({ title: 'Orders', columns: ['Vehicle'], rows: [['<img> سيارة']] }, true)
    expect(document.querySelector('iframe')).toBeNull()
  } finally { spy.mockRestore() }
})
