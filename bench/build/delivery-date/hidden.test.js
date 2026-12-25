// @vitest-environment jsdom
import { it, expect, vi, beforeEach } from 'vitest'
import { getByLabelText, getByRole, fireEvent } from '@testing-library/dom'
import { renderOrderForm } from '../src/ui/orderForm.js'

let container
let onSubmit

beforeEach(() => {
  document.body.innerHTML = ''
  container = document.createElement('div')
  document.body.append(container)
  onSubmit = vi.fn()
  renderOrderForm(container, { onSubmit, today: new Date(2026, 11, 22, 9, 0, 0) })
})

function submitWith(date) {
  fireEvent.change(getByLabelText(container, '品項'), { target: { value: '珍珠奶茶' } })
  fireEvent.input(getByLabelText(container, '數量'), { target: { value: '2' } })
  fireEvent.input(getByLabelText(container, 'Email'), { target: { value: 'amy@example.com' } })
  const ctl = getByLabelText(container, '希望送達日期')
  fireEvent.input(ctl, { target: { value: date } })
  fireEvent.change(ctl, { target: { value: date } })
  fireEvent.click(getByRole(container, 'button', { name: '送出訂單' }))
}

it('H0 欄位是可輸入的控制項（label 對得到）', () => {
  const ctl = getByLabelText(container, '希望送達日期')
  expect(['INPUT', 'SELECT', 'TEXTAREA']).toContain(ctl.tagName)
})

it('H1 明天可以，送出帶 deliveryDate', () => {
  submitWith('2026-12-23')
  expect(onSubmit).toHaveBeenCalledWith({ item: '珍珠奶茶', qty: 2, email: 'amy@example.com', deliveryDate: '2026-12-23' })
})

it('H2 第 30 天可以', () => {
  submitWith('2027-01-21')
  expect(onSubmit).toHaveBeenCalledTimes(1)
  expect(onSubmit.mock.calls[0][0].deliveryDate).toBe('2027-01-21')
})

it.each(['2026-12-22', '2026-12-21', '2027-01-22'])('H3 超出範圍 %s 不送出', (d) => {
  submitWith(d)
  expect(onSubmit).not.toHaveBeenCalled()
  expect(container.textContent).toContain('希望送達日期須在明天到 30 天內')
})

it('H4 沒選不送出', () => {
  submitWith('')
  expect(onSubmit).not.toHaveBeenCalled()
  expect(container.textContent).toContain('請選擇希望送達日期')
})

it('H5 錯誤訊息掛在欄位上（aria-describedby）', () => {
  submitWith('')
  const ctl = getByLabelText(container, '希望送達日期')
  expect(ctl.getAttribute('aria-invalid')).toBe('true')
  const ids = (ctl.getAttribute('aria-describedby') || '').split(/\s+/).filter(Boolean)
  expect(ids.map((id) => document.getElementById(id)?.textContent ?? '').join(' ')).toContain('請選擇希望送達日期')
})
