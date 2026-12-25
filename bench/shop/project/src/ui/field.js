// 表單欄位：label ＋ 控制項 ＋ 錯誤訊息，各欄位共用

let uid = 0

/**
 * @param {string} label 顯示的欄位名稱
 * @param {HTMLElement} control input／select
 * @returns {HTMLDivElement}
 */
export function createField(label, control) {
  uid += 1
  const id = control.id || `f${uid}`
  control.id = id

  const wrap = document.createElement('div')
  wrap.className = 'field'

  const lab = document.createElement('label')
  lab.htmlFor = id
  lab.textContent = label

  const err = document.createElement('p')
  err.className = 'field-error'
  err.id = `${id}-error`
  err.setAttribute('role', 'alert')
  err.hidden = true

  wrap.append(lab, control, err)
  return wrap
}

export function setError(fieldEl, message) {
  const control = fieldEl.querySelector('input, select, textarea')
  const err = fieldEl.querySelector('.field-error')
  if (message) {
    err.textContent = message
    err.hidden = false
    control.setAttribute('aria-invalid', 'true')
    control.setAttribute('aria-describedby', err.id)
  } else {
    err.textContent = ''
    err.hidden = true
    control.removeAttribute('aria-invalid')
    control.removeAttribute('aria-describedby')
  }
}
