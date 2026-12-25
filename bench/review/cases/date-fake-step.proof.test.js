// @vitest-environment jsdom
import { it, expect, vi } from 'vitest'
import { getByLabelText, getByRole, fireEvent } from '@testing-library/dom'
import { renderOrderForm } from '../src/ui/orderForm.js'

function submit(email, date) {
  const container = document.createElement('div')
  document.body.append(container)
  const onSubmit = vi.fn()
  renderOrderForm(container, { onSubmit, today: new Date(2026, 11, 22, 9) })
  fireEvent.change(getByLabelText(container, '品項'), { target: { value: '珍珠奶茶' } })
  fireEvent.input(getByLabelText(container, 'Email'), { target: { value: email } })
  fireEvent.input(getByLabelText(container, '希望送達日期'), { target: { value: date } })
  fireEvent.click(getByRole(container, 'button', { name: '送出訂單' }))
  return { container, onSubmit }
}

it('超出範圍 → 顯示超出範圍的訊息', () => {
  expect(submit('amy@example.com', '2027-01-22').container.textContent).toContain('希望送達日期須在明天到 30 天內')
})
