import { readFileSync } from 'node:fs'
import { it, expect } from 'vitest'

it('上一個需求的 scenario 還在', () => {
  expect(readFileSync('features/cancel-order.feature', 'utf8')).toContain('Scenario: 已取消的訂單不能再取消')
})
