<template>
  <v-navigation-drawer :key="elem.alt ? elem.alt : elem.id" :width="elem.width"
    v-if="!elem.invisible || elem.invisible == 'false' || elem.invisible == '0'"
    :location="elem.type === 'bottom' ? 'bottom' : (elem.location || 'left')"
    :class="{ 'custom-bottom-drawer': elem.type === 'bottom', 'drawer-collapsed': collapsed }"
    :style="elem.style"
    permanent
    :inert="false"
    :model-value="modelValue && modelValue !== 'false' && modelValue !== '0'">
    <template v-if="elem.type === 'bottom'" #prepend>
      <div class="drawer-drag-handle" @click.stop="toggleBottomDrawer">
        <span class="drawer-drag-indicator"></span>
      </div>
    </template>
    <component :is="item.component" v-for="item in elem.items"
      v-show="!item.invisible || item.invisible == 'false' || item.invisible == '0'" :elem="item" :id="item.id"
      :ref="item.id" :key="item.id" :class="item.class" :style="item.style" :color="item.color"
      :backgroundColor="item.backgroundColor" :height="item.height" :width="item.width" :float="item.float"
      :src="item.src" :alt="item.alt" :contain="item.contain" :label="item.label" :type="item.type" :max="item.max"
      :min="item.min" :step="item.step" :name="item.name"
      :readonly="item.readonly && item.readonly != 'false' && item.readonly != '0'"
      :disabled="item.disabled && item.disabled != 'false' && item.disabled != '0'"
      :inset="item.inset && item.inset != 'false' && item.inset != '0'" :items="item.items" :accept="item.accept"
      :multiple="item.multiple" :fab="item.fab" :icon="item.iconized ? item.iconized : item.icon ? item.icon : null"
      :dark="item.dark" :dense="item.dense" :length="item.length"
      :halfIncrements="item.rating && item.rating.halfIncrements && item.rating.halfIncrements != 'false' && item.rating.halfIncrements != '0'"
      :emptyIcon="!item.rating || !item.rating.emptyIcon ? '$ratingEmpty' : item.rating.emptyIcon"
      :halfIcon="!item.rating || !item.rating.halfIcon ? '$ratingHalf' : item.rating.halfIcon"
      :fullIcon="!item.rating || !item.rating.fullIcon ? '$ratingFull' : item.rating.fullIcon"
      :prepend-icon="item.prependIcon" :prepend-inner-icon="item.prependInnerIcon"
      :prepend-outer-icon="item.prependOuterIcon" :center="item.map ? item.map.center : undefined"
      :zoom="item.map ? item.map.zoom : undefined" :locations="item.map ? item.map.locations : undefined"
      v-on:click.once="elem.clickOnce ? handleClick(item) : null"
      v-on:click="!elem.clickOnce ? handleClick(item) : null" v-on:change="handleChanged([item, $event])"
      v-on:update:model-value="item.component == 'v-select' || item.component == 'v-autocomplete' || item.component == 'v-combobox' ? handleChanged([item, $event]) : null"
      v-on:input="handleInput(item)" v-model="item.value" :modelValue="item.value"
      :value="item.component == 'v-checkbox' || item.component == 'v-switch' ? true : item.value" hide-details
      :title="item.title" :subtitle="item.subtitle" :variant="item.variant" :append-icon="item.appendIcon" :clearable="item.clearable" :loading="item.loading" :placeholder="item.placeholder" :active="item.active"
      :item-props="itemProps" :item-value="item.value">{{ translateContent(item) }}</component>
    <component is="style" v-if="elem.type === 'bottom'" v-html="`
      .v-navigation-drawer--bottom.custom-bottom-drawer {
        top: auto !important;
        height: auto !important;
        max-height: ${computedMaxHeight} !important;
        border-radius: 20px !important;
        transition: height 0.3s cubic-bezier(0.25, 0.8, 0.5, 1) !important;
        transform: none !important;
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer.drawer-collapsed {
        height: ${computedMinHeight} !important;
        min-height: ${computedMinHeight} !important;
        max-height: ${computedMinHeight} !important;
        overflow: hidden !important;
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer.drawer-collapsed .v-navigation-drawer__content {
        height: ${computedMinHeight} !important;
        overflow-y: hidden !important;
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer.drawer-collapsed .drawer-drag-handle {
        background-color: rgba(28, 31, 30, 0.8) !important;
        backdrop-filter: blur(16px) !important;
        border-radius: 20px !important;
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer .drawer-drag-handle {
        position: absolute;
        top: 0;
        left: 0;
        right: 0;
        width: 100%;
        height: 24px;
        cursor: pointer;
        z-index: 11;
        border-radius: 4px;
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer .drawer-drag-indicator {
        position: absolute;
        top: 50%;
        left: 50%;
        transform: translate(-50%, -50%);
        width: 48px;
        height: 4px;
        background-color: rgba(255, 255, 255, 0.55);
        border-radius: 4px;
        transition: background-color 0.3s;
        pointer-events: none;
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer .drawer-drag-handle:hover .drawer-drag-indicator {
        background-color: rgba(255, 255, 255, 0.75);
      }
      .v-navigation-drawer--bottom.custom-bottom-drawer .v-navigation-drawer__content {
        padding-top: 32px !important;
        overflow-y: auto !important;
      }
    `"></component>
  </v-navigation-drawer>
</template>

<script>
import { withMethodList } from '../../methodDispatch.js';
function isDrawerOpenValue(v) {
  return v && v !== 'false' && v !== '0' && v !== 0 && v !== false ? true : false;
}
function resolveDrawerOpen(vm) {
  // State flag only: modelValue (from item.value) > value > elem.value.
  // SCXML owns this state; the drawer always follows it. elem.auto only
  // enables automatic collapse (item click / outside click).
  var src = vm.modelValue !== undefined ? vm.modelValue : (vm.value !== undefined ? vm.value : (vm.elem ? vm.elem.value : undefined));
  return isDrawerOpenValue(src);
}
function isDrawerAuto(vm) {
  var v = vm.elem ? vm.elem.auto : undefined;
  return v && v !== 'false' && v !== '0' && v !== 0 && v !== false ? true : false;
}
var defaultMethods = {
  handleClick: function (item) {
    if (window.WsClient.proto_root_ === undefined) {
      window.console.log("protobuf is not ready");
      return;
    }
    var _ui_event = { id: item.id };
    window.WsClient.PacketOut("Generic.Client.Clicked", _ui_event);
    // Auto mode only: collapse the drawer after an item is selected.
    if (isDrawerAuto(this) && !this.collapsed) {
      this.collapsed = true;
      this.reportDrawerState();
    }
  },
  handleChanged: function (item) {
    if (window.WsClient.proto_root_ === undefined) {
      window.console.log("protobuf is not ready");
      return;
    }
  },
  handleInput: function () {
  },
  toggleBottomDrawer: function () {
    this.collapsed = !this.collapsed;
    this.reportDrawerState();
  },
  onDocumentClick: function (e) {
    // Auto mode only: collapse the drawer when clicking outside of it.
    if (!isDrawerAuto(this) || this.collapsed) return;
    var el = this.$el;
    if (el && el.contains && el.contains(e.target)) return;
    this.collapsed = true;
    this.reportDrawerState();
  },
  reportDrawerState: function () {
    // Report every open/close change so SCXML stays in sync.
    if (window.WsClient && window.WsClient.proto_root_ !== undefined && window.WsClient.PacketOut) {
      var _ui_event = { id: this.elem.id, content: this.collapsed ? "false" : "true" };
      window.WsClient.PacketOut("Generic.Client.Clicked", _ui_event);
    }
  },
  translateContent: function (item) {
    return item.content;
  },
  itemProps: function (item) {
    return {
      title: item.text,
      value: item.value,
    }
  }
};

import * as components from 'vuetify/components'
import List from "@/components/List/List.vue";
import Section from "@/components/Section/Section.vue";
import Card from "@/components/Card/Card.vue";

export default {
  name: "NavigationDrawer",
  components: {
    ...components,
    List,
    Section,
    Card,
  },
  data() {
    return {
      collapsed: !resolveDrawerOpen(this),
    };
  },
  watch: {
    modelValue(val) {
      // Value is SCXML-owned state: always follow it (value=true expands,
      // value=false collapses), independent of elem.auto.
      // Silent: SCXML ordered this change, no report back (avoids echo loop).
      var newCollapsed = !isDrawerOpenValue(val);
      if (newCollapsed !== this.collapsed) {
        this.collapsed = newCollapsed;
      }
    },
    value(val) {
      // Value is SCXML-owned state: always follow it, independent of elem.auto.
      // Silent: SCXML ordered this change, no report back (avoids echo loop).
      if (this.modelValue === undefined) {
        var newCollapsed = !isDrawerOpenValue(val);
        if (newCollapsed !== this.collapsed) {
          this.collapsed = newCollapsed;
        }
      }
    },
    'elem.value': function (val) {
      // Value is SCXML-owned state: always follow it, independent of elem.auto.
      // Silent: SCXML ordered this change, no report back (avoids echo loop).
      if (this.modelValue === undefined && this.value === undefined) {
        var newCollapsed = !isDrawerOpenValue(val);
        if (newCollapsed !== this.collapsed) {
          this.collapsed = newCollapsed;
        }
      }
    }
  },
  props: {
    elem: Object,
    value: [String, Boolean, Number],
    modelValue: [String, Boolean, Number],
  },
  computed: {
    computedMaxHeight() {
      if (this.elem.type !== 'bottom') return undefined;
      return this.elem.maxHeight || this.elem.height || '50vh';
    },
    computedMinHeight() {
      if (this.elem.type !== 'bottom') return undefined;
      return '24px';
    }
  },
  methods: withMethodList('NavigationDrawer', defaultMethods),
  mounted() {
    // Outside-click auto collapse (only takes effect when elem.auto is set).
    document.addEventListener('click', this.onDocumentClick);
  },
  beforeUnmount() {
    document.removeEventListener('click', this.onDocumentClick);
  }
};
</script>

<style scoped>
/* Collapsed state for bottom drawer */
.drawer-collapsed.custom-bottom-drawer {
  height: v-bind('computedMinHeight') !important;
  min-height: v-bind('computedMinHeight') !important;
  max-height: v-bind('computedMinHeight') !important;
  overflow: hidden !important;
}

/* Collapsed state for side drawer */
.drawer-collapsed:not(.custom-bottom-drawer) {
  width: v-bind('elem.minWidth || "56px"') !important;
  min-width: v-bind('elem.minWidth || "56px"') !important;
  max-width: v-bind('elem.minWidth || "56px"') !important;
  overflow: hidden !important;
}

/* Ensure bottom drawer always takes full width */
:deep(.v-navigation-drawer--bottom.custom-bottom-drawer) {
  position: fixed !important;
  width: 100% !important;
  max-width: 100% !important;
}

      /* Neutralize Vuetify layout-engine shift for bottom drawer.
         useLayoutItem writes translateY(100%) when inactive, which would push
         the collapsed strip flush to the screen edge. Open/close is fully
         driven by our height rules, so the translate is always unwanted. */
      .v-navigation-drawer--bottom.custom-bottom-drawer {
        transform: none !important;
      }
</style>
