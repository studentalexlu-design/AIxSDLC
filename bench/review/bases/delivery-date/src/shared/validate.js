const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

export function isValidEmail(value) {
  return typeof value === 'string' && EMAIL.test(value.trim())
}

/** 整數且在 [min, max] 之間 */
export function isIntInRange(value, min, max) {
  return Number.isInteger(value) && value >= min && value <= max
}

/** YYYY-MM-DD 字串且在 [min, max] 之間（同格式的字串可直接比大小） */
export function isDateInRange(value, min, max) {
  return /^\d{4}-\d{2}-\d{2}$/.test(value) && value >= min && value <= max
}
