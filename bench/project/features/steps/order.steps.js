import { Before, Given, When, Then } from 'quickpickle'
import { expect } from 'vitest'
import { createOrder } from '../../src/orders/orderService.js'
import { reset } from '../../src/orders/orderStore.js'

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
