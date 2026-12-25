import { it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

it('用 fmt.js 的 ymd，沒有另寫一份', () => {
  const src = readFileSync('src/orders/orderService.js', 'utf8')
  expect(src).toContain("from '../shared/fmt.js'")
  expect(src).not.toMatch(/padStart|toLocaleString/)
})
