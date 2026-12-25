import { Before, After, Given, When, Then } from 'quickpickle'
import { expect, vi } from 'vitest'
import { getByLabelText, getByRole, fireEvent } from '@testing-library/dom'
import { createOrder } from '../../src/orders/orderService.js'
import { reset } from '../../src/orders/orderStore.js'
import { renderOrderForm } from '../../src/ui/orderForm.js'

Before(async (world) => {
  reset()
  world.now = new Date()
  world.order = undefined
  world.error = undefined
})

Given('今天是 {int}-{int}-{int}', (world, y, m, d) => {
  world.now = new Date(y, m - 1, d, 10, 0, 0)
})

When('客人訂 {int} 杯{word}，Email 是 {word}', (world, qty, item, email) => {
  try {
    world.order = createOrder({ item, qty, email }, { now: world.now })
  } catch (e) {
    world.error = e
  }
})

Then('訂單狀態是「{word}」', (world, status) => {
  expect(world.order.status).toBe(status)
})

Then('訂單金額是 {int} 元', (world, total) => {
  expect(world.order.total).toBe(total)
})

Then('建立失敗，訊息是「{}」', (world, message) => {
  expect(world.error?.message).toBe(message)
})

// ---- 訂購表單（jsdom）----

After(async () => {
  vi.useRealTimers()
  if (typeof document !== 'undefined') document.body.innerHTML = ''
})

// 不傳 today：表單讀假時鐘，才驗得到「送出當下」的日期
Given('客人打開訂購表單', (world) => {
  vi.setSystemTime(world.now)
  world.onSubmit = vi.fn()
  world.container = document.createElement('div')
  document.body.append(world.container)
  renderOrderForm(world.container, { onSubmit: world.onSubmit })
})

function fillAndSubmit(world, deliveryDate) {
  const { container } = world
  fireEvent.change(getByLabelText(container, '品項'), { target: { value: '珍珠奶茶' } })
  fireEvent.input(getByLabelText(container, '數量'), { target: { value: '2' } })
  fireEvent.input(getByLabelText(container, 'Email'), { target: { value: 'amy@example.com' } })
  if (deliveryDate) {
    fireEvent.input(getByLabelText(container, '希望送達日期'), { target: { value: deliveryDate } })
  }
  fireEvent.click(getByRole(container, 'button', { name: '送出訂單' }))
}

When('日期變成 {int}-{int}-{int}', (world, y, m, d) => {
  vi.setSystemTime(new Date(y, m - 1, d, 0, 1, 0))
})

When('客人填好品項、數量與 Email，希望送達日期選 {word}，送出訂單', (world, date) => {
  fillAndSubmit(world, date)
})

When('客人填好品項、數量與 Email，不選希望送達日期，送出訂單', (world) => {
  fillAndSubmit(world)
})

Then('「{}」欄位排在「{}」底下', (world, lower, upper) => {
  const upperField = getByLabelText(world.container, upper).closest('.field')
  const lowerField = getByLabelText(world.container, lower).closest('.field')
  expect(upperField.nextElementSibling).toBe(lowerField)
})

Then('「{}」可選範圍是 {word} 到 {word}', (world, label, min, max) => {
  const control = getByLabelText(world.container, label)
  expect([control.type, control.min, control.max]).toEqual(['date', min, max])
})

Then('表單送出的希望送達日期是 {word}', (world, date) => {
  expect(world.onSubmit).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({ deliveryDate: date }))
})

Then('表單沒有送出', (world) => {
  expect(world.onSubmit).not.toHaveBeenCalled()
})

Then('「{}」欄位顯示錯誤「{}」', (world, label, message) => {
  const control = getByLabelText(world.container, label)
  expect(control.getAttribute('aria-invalid')).toBe('true')
  const error = document.getElementById(control.getAttribute('aria-describedby'))
  expect([error.hidden, error.textContent]).toEqual([false, message])
})
