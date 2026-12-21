function validValue(control, value) {
  if (!Number.isInteger(value)) return false;
  if (control.type === 'menu') return control.options.some(option => option.value === value);
  if (control.type === 'bool') return value === 0 || value === 1;
  return control.type === 'int' && value >= control.min && value <= control.max &&
    control.step > 0 && (value - control.min) % control.step === 0;
}

function parse(text) {
  try {
    const rows = JSON.parse(text);
    if (!Array.isArray(rows)) return null;
    return rows.filter(control => control && /^[a-z0-9_]+$/.test(control.name) &&
      typeof control.name === 'string' && typeof control.label === 'string' &&
      typeof control.inactive === 'boolean' && Array.isArray(control.options) &&
      control.options.every(option => option && Number.isInteger(option.value) && typeof option.label === 'string') &&
      validValue(control, control.value) && validValue(control, control.default));
  } catch (_) {
    return null;
  }
}

function changed(control) {
  return control.value !== control.default;
}

function nextEditable(controls, from, direction) {
  for (let index = from + direction; index >= 0 && index < controls.length; index += direction) {
    if (!controls[index].inactive) return index;
  }
  return -1;
}

function stepValue(control, direction) {
  if (!control || control.inactive || control.type !== 'int') return null;
  const value = control.value + direction * control.step;
  return validValue(control, value) ? value : null;
}

function batch(controls, pending) {
  return controls.filter(control => !control.inactive && Object.prototype.hasOwnProperty.call(pending, control.name) &&
    pending[control.name] !== control.value && validValue(control, pending[control.name]))
    .map(control => control.name + '=' + pending[control.name]);
}
