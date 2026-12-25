// @vitest-environment jsdom
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { getByLabelText, getByRole, fireEvent } from '@testing-library/dom'
import { renderOrderForm } from '../src/ui/orderForm.js'

let container
let onSubmit

beforeEach(() => {
  document.body.innerHTML = ''
  container = document.createElement('div')
  document.body.append(container)
  onSubmit = vi.fn()
  renderOrderForm(container, { onSubmit })
})

function fill({ item = '珍珠奶茶', qty = '2', email = 'amy@example.com' } = {}) {
  fireEvent.change(getByLabelText(container, '品項'), { target: { value: item } })
  fireEvent.input(getByLabelText(container, '數量'), { target: { value: qty } })
  fireEvent.input(getByLabelText(container, 'Email'), { target: { value: email } })
}

describe('訂購表單', () => {
  it('填好送出 → onSubmit 收到訂單資料', () => {
    fill()
    fireEvent.click(getByRole(container, 'button', { name: '送出訂單' }))
    expect(onSubmit).toHaveBeenCalledWith({ item: '珍珠奶茶', qty: 2, email: 'amy@example.com' })
  })

  it('Email 格式錯 → 不送出、欄位底下顯示錯誤', () => {
    fill({ email: 'amy' })
    fireEvent.click(getByRole(container, 'button', { name: '送出訂單' }))
    expect(onSubmit).not.toHaveBeenCalled()
    const email = getByLabelText(container, 'Email')
    expect(email.getAttribute('aria-invalid')).toBe('true')
    expect(document.getElementById(email.getAttribute('aria-describedby')).textContent).toBe('Email 格式不正確')
  })
})
