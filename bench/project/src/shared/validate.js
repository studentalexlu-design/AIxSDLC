const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

export function isValidEmail(value) {
  return typeof value === 'string' && EMAIL.test(value.trim())
}

/** 整數且在 [min, max] 之間 */
export function isIntInRange(value, min, max) {
  return Number.isInteger(value) && value >= min && value <= max
}
