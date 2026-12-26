/**
 * Validates that all fields in the ELEM_PAIR have content.
 * If any field is empty, it sets the message dialog properties and returns false.
 * @param ELEM_PAIR Array of elements to check
 * @param msgDialog The message dialog object to show if validation fails
 * @returns true if all fields are valid, false otherwise
 */
export function validateInAllFields(ELEM_PAIR: any[], msgDialog: any): boolean {
  let _check_result = true;
  ELEM_PAIR.every((element) => {
    if (!element.content) {
      let _content = JSON.parse(msgDialog.elem.content);
      _content["question"] = element.title;
      msgDialog.elem.content = JSON.stringify(_content);
      msgDialog.dialog = true;
      _check_result = false;
      return false;
    }
    return true;
  });
  return _check_result;
}

/**
 * Collects values from a group object and pushes them to a valueList array.
 * @param groupObj The group object containing elements
 * @param valueList The array to push the collected values into
 * @param keymap A mapping of element IDs to their desired keys in the valueList
 */
export function collectAllValues(groupObj: any, output: Record<string, any>, keymap: Record<string, string>): void {
  groupObj.elem.items.forEach((element: any) => {
    switch (element.component) {
      case "GridSection": {
        let _itemList: Record<string, any> = {};
        element.items.forEach((element2: any) => {
          if (element2.component == 'v-checkbox') {
            if (groupObj.$refs[element.id][0].$refs[element2.id][0].modelValue)
              _itemList[element2.id] = true;
          } else {
            _itemList[element2.id] = groupObj.$refs[element.id][0].$refs[element2.id][0].modelValue;
          }
        });
        output[keymap[element.id]] = JSON.stringify(_itemList);
        break;
      }
      case "v-text-field":
      case "v-textarea":
      case "v-select":
        output[keymap[element.id]] = groupObj.$refs[element.id][0].modelValue;
        break;
      case "v-checkbox":
        if (groupObj.$refs[element.id][0].modelValue)
          output[keymap[element.id]] = groupObj.$refs[element.id][0].modelValue;
        break;
      case "DatePicker":
        output[keymap[element.id]] = groupObj.$refs[element.id][0].value;
        break;
      case "Section":
      case "Section_L1":
      case "Section_L2":
      case "Section_L3":
      case "Container":
        if (groupObj.$refs[element.id] && groupObj.$refs[element.id][0]) {
          collectAllValues(groupObj.$refs[element.id][0], output, keymap);
        }
        break;
      default:
        break;
    }
  });
}

/**
 * Enforces string length boundaries on values in the output object based on a boundary map.
 * @param output The JSON object of values to check and truncate
 * @param BOUNDARY_MAP A map of keys to their maximum allowed lengths
 */
export function checkBoundary(output: Record<string, any>, BOUNDARY_MAP: any): void {
  Object.keys(output).forEach((key) => {
    if (BOUNDARY_MAP[key] && BOUNDARY_MAP[key].length && typeof output[key] === 'string' && output[key].length > BOUNDARY_MAP[key].length) {
      output[key] = output[key].substr(0, BOUNDARY_MAP[key].length);
    }
  });
}
