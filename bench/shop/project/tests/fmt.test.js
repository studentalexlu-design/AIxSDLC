import { describe, it, expect } from 'vitest'
import { money, ymd } from '../src/shared/fmt.js'
import { invoiceLine } from '../src/invoice/invoice.js'

describe('fmt', () => {
  it('金額加千分位與 NT$', () => {
    expect(money(1234)).toBe('NT$1,234')
    expect(money(60)).toBe('NT$60')
  })

  it('日期是 yyyy/MM/dd', () => {
    expect(ymd(new Date(2026, 0, 5))).toBe('2026/01/05')
  })
})

describe('invoiceLine', () => {
  it('品名、數量、金額、日期', () => {
    const order = { item: '紅茶', qty: 40, total: 1400, createdAt: new Date(2026, 11, 22) }
    expect(invoiceLine(order)).toBe('紅茶 x40　NT$1,400　2026/12/22')
  })
})
