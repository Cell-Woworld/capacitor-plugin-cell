// Shared methodList dispatch helper for all Bio.Cell components.
// Bindings from methodList are resolved AT CALL TIME (not at mount), so that
// OTA-updated function code takes effect without remounting the renderer.
// Results are cached per component instance, keyed by a content signature of
// the current methodList (identity changes do not trigger recompiles).

export function lookupMethod(vm, componentName, functionName) {
  var root = vm.$root;
  var ml = root ? root.methodList : null;
  var entries = Array.isArray(ml) ? ml : [];
  var sig = entries.map(function (e) { return e && (e.component + ':' + e.functionName + ':' + (e.functionValue || '')); }).join('|');
  var cache = vm._mlCache;
  if (!cache || cache.sig !== sig) {
    cache = vm._mlCache = { sig: sig, map: {} };
    for (var i = 0; i < entries.length; i++) {
      var entry = entries[i];
      if (!entry || entry.component !== componentName) continue;
      if (!entry.functionName || !entry.functionValue) continue;
      try {
        cache.map[entry.functionName] = new Function("item", entry.functionValue);
      } catch (e) {
        if (window.console && window.console.error) {
          window.console.error('[cell-ui] methodList compile failed for ' + componentName + '.' + entry.functionName, e);
        }
      }
    }
  }
  return cache.map[functionName] || null;
}

// Wrap a set of default (internal) methods with methodList dispatch:
// if a matching entry exists in the current methodList, it wins;
// otherwise the original default behaviour is used unchanged.
export function withMethodList(componentName, defaultMethods) {
  var out = {};
  Object.keys(defaultMethods).forEach(function (name) {
    var fallback = defaultMethods[name];
    out[name] = function () {
      var fn = lookupMethod(this, componentName, name);
      if (fn) return fn.apply(this, arguments);
      return fallback.apply(this, arguments);
    };
  });
  return out;
}
