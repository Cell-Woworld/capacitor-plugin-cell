<template>
  <div class="fab-menu" :style="positionStyle" @mousedown="startDrag" @touchstart="startDrag">
    <v-btn :color="elem.color || 'primary'" :class="['fab-trigger', elem.class]" :style="[triggerStyle, elem.style]" :size="elem.size || 'large'"
      elevation="4" icon @click.stop="toggleMenu">
      <v-icon>{{ isShow ? (elem.activeIcon || 'mdi-close') : (elem.icon || 'mdi-menu') }}</v-icon>
    </v-btn>

    <v-expand-transition>
      <v-card v-show="isShow" class="fab-content" elevation="8" @mousedown.stop @touchstart.stop>
        <v-list v-if="elem.items && elem.items.length > 0" :density="elem.density || undefined">
          <template v-for="item in elem.items" :key="item.id">
            <component :is="item.component" v-if="!item.invisible || item.invisible == 'false' || item.invisible == '0'"
              :title="item.title" :subtitle="item.subtitle" :variant="item.variant" :append-icon="item.appendIcon" :clearable="item.clearable" :loading="item.loading" :placeholder="item.placeholder" :active="item.active"
              :prepend-icon="item.prependIcon" :prepend-inner-icon="item.prependInnerIcon" :prepend-outer-icon="item.prependOuterIcon"
              :type="item.type" :max="item.max"
              :elem="item" :id="item.id" v-on:click="handleClick(item)">
              {{ translateContent(item) }}
            </component>
          </template>
        </v-list>
      </v-card>
    </v-expand-transition>
    
    <component is="style">
      .fab-menu {
        display: flex;
        flex-direction: column;
        align-items: center;
        transition: none;
      }
      .fab-menu > .v-btn.fab-trigger.v-btn--icon {
        width: var(--v-btn-height, 48px) !important;
        min-width: var(--v-btn-height, 48px) !important;
        height: var(--v-btn-height, 48px) !important;
        padding: 0 !important;
        border-radius: 50% !important;
      }
      .fab-content {
        margin-top: 12px !important;
        margin-left: 12px !important;
        margin-right: 12px !important;
        min-width: 220px !important;
        border-radius: 20px !important;
        background: rgba(28, 31, 30, 0.85) !important;
        backdrop-filter: blur(16px) !important;
        border: 1px solid rgba(255, 255, 255, 0.08) !important;
        box-shadow: 0 8px 32px rgba(0, 0, 0, 0.4) !important;
        overflow: hidden !important;
      }
      .fab-content .v-list {
        background: transparent !important;
      }
    </component>
  </div>
</template>

<script>
import * as components from 'vuetify/components'
import List from "@/components/List/List.vue";
import IconButton from "@/components/Button/IconButton.vue";

function isFabOpenValue(v) {
  return v && v !== 'false' && v !== '0' && v !== 0 && v !== false ? true : false;
}
function resolveFabOpen(vm) {
  // State flag only: modelValue (from item.value) > value > elem.value.
  // SCXML owns this state; the menu always follows it. elem.auto only
  // enables automatic collapse (item click / outside click).
  var src = vm.modelValue !== undefined ? vm.modelValue : (vm.value !== undefined ? vm.value : (vm.elem ? vm.elem.value : undefined));
  return isFabOpenValue(src);
}
function isFabAuto(vm) {
  var v = vm.elem ? vm.elem.auto : undefined;
  return v && v !== 'false' && v !== '0' && v !== 0 && v !== false ? true : false;
}

export default {
  name: "FabMenu",
  components: {
    ...components,
    List,
    IconButton,
  },
  props: {
    elem: Object,
    value: [String, Boolean, Number],
    modelValue: [String, Boolean, Number],
  },
  data() {
    const saved = (() => {
      try { return JSON.parse(localStorage.getItem('fab_menu_pos') || 'null'); } catch { return null; }
    })();
    const isLeft = this.elem && this.elem.type === 'left';
    return {
      isShow: resolveFabOpen(this),
      isDragging: false,
      x: saved ? saved.x : (isLeft ? 16 : window.innerWidth - 56 - 24),
      y: saved ? saved.y : (isLeft ? 16 : window.innerHeight - 150),
      align: saved ? saved.align : (isLeft ? 'left' : 'right'),
      startX: 0,
      startY: 0,
      startElementX: 0,
      startElementY: 0,
      dragThreshold: 5,
      moved: false
    };
  },
  computed: {
    positionStyle() {
      return {
        position: 'fixed',
        left: this.x + 'px',
        top: this.y + 'px',
        zIndex: 2000,
        touchAction: 'none',
        alignItems: this.align === 'left' ? 'flex-start' : 'flex-end'
      };
    },
    triggerStyle() {
      const raw = this.elem ? this.elem.size : undefined;
      const n = Number(raw);
      if (raw !== undefined && raw !== '' && !Number.isNaN(n) && String(raw).trim() !== '') {
        const px = n + 'px';
        return { '--v-btn-height': px, width: 'var(--v-btn-height)', height: 'var(--v-btn-height)', minWidth: 'var(--v-btn-height)' };
      }
      return { width: 'var(--v-btn-height, 48px)', height: 'var(--v-btn-height, 48px)', minWidth: 'var(--v-btn-height, 48px)' };
    }
  },
  methods: {
    toggleMenu(e) {
      if (this.moved) {
        this.moved = false;
        return;
      }
      this.isShow = !this.isShow;
      this.reportMenuState();
    },
    reportMenuState() {
      // Report every open/close change so SCXML stays in sync.
      if (window.WsClient && window.WsClient.proto_root_ !== undefined && window.WsClient.PacketOut) {
        var _ui_event = { id: this.elem.id, content: this.isShow ? "true" : "false" };
        window.WsClient.PacketOut("Generic.Client.Clicked", _ui_event);
      }
    },
    applyOpenState(open) {
      // Silent: SCXML ordered this change, no report back (avoids echo loop).
      if (open !== this.isShow) {
        this.isShow = open;
      }
    },
    onDocumentClick(e) {
      // Auto mode: collapse the menu when clicking outside of it.
      if (!isFabAuto(this) || !this.isShow) return;
      var el = this.$el;
      if (el && el.contains && el.contains(e.target)) return;
      this.isShow = false;
      this.reportMenuState();
    },
    startDrag(e) {
      if (e.type === 'mousedown' && e.button !== 0) return;
      this.isDragging = true;
      this.moved = false;

      const clientX = e.type.includes('touch') ? e.touches[0].clientX : e.clientX;
      const clientY = e.type.includes('touch') ? e.touches[0].clientY : e.clientY;

      this.startX = clientX;
      this.startY = clientY;
      this.startElementX = this.x;
      this.startElementY = this.y;

      window.addEventListener('mousemove', this.onDrag, { passive: false });
      window.addEventListener('touchmove', this.onDrag, { passive: false });
      window.addEventListener('mouseup', this.stopDrag);
      window.addEventListener('touchend', this.stopDrag);
    },
    onDrag(e) {
      if (!this.isDragging) return;
      const clientX = e.type.includes('touch') ? e.touches[0].clientX : e.clientX;
      const clientY = e.type.includes('touch') ? e.touches[0].clientY : e.clientY;

      const dx = clientX - this.startX;
      const dy = clientY - this.startY;

      if (Math.abs(dx) > this.dragThreshold || Math.abs(dy) > this.dragThreshold) {
        this.moved = true;
      }

      this.x = this.startElementX + dx;
      this.y = this.startElementY + dy;
      e.preventDefault();
    },
    stopDrag(e) {
      this.isDragging = false;
      window.removeEventListener('mousemove', this.onDrag);
      window.removeEventListener('touchmove', this.onDrag);
      window.removeEventListener('mouseup', this.stopDrag);
      window.removeEventListener('touchend', this.stopDrag);

      const screenWidth = window.innerWidth;
      const btnWidth = 56;
      if (this.x + btnWidth / 2 < screenWidth / 2) {
        this.x = 24;
        this.align = 'left';
      } else {
        this.x = screenWidth - 24 - btnWidth;
        this.align = 'right';
      }

      const screenHeight = window.innerHeight;
      if (this.y < 16) this.y = 16;
      if (this.y > screenHeight - 16 - btnWidth) this.y = screenHeight - 16 - btnWidth;

      // Persist position
      try {
        localStorage.setItem('fab_menu_pos', JSON.stringify({ x: this.x, y: this.y, align: this.align }));
      } catch { }
    },
    handleClick(item) {
      if (window.WsClient.proto_root_ === undefined) {
        window.console.log("protobuf is not ready");
        return;
      }
      var _ui_event = { id: item.id };
      window.WsClient.PacketOut("Generic.Client.Clicked", _ui_event);
      // Auto mode: collapse the menu after any item is selected.
      if (isFabAuto(this) && this.isShow) {
        this.isShow = false;
        this.reportMenuState();
      }
    },
    translateContent(item) {
      return item.content || '';
    }
  },
  watch: {
    modelValue(val) {
      // Value is SCXML-owned state: always follow it, independent of elem.auto.
      this.applyOpenState(isFabOpenValue(val));
    },
    value(val) {
      // Value is SCXML-owned state: always follow it, independent of elem.auto.
      if (this.modelValue === undefined) {
        this.applyOpenState(isFabOpenValue(val));
      }
    },
    'elem.value': function (val) {
      // Value is SCXML-owned state: always follow it, independent of elem.auto.
      if (this.modelValue === undefined && this.value === undefined) {
        this.applyOpenState(isFabOpenValue(val));
      }
    }
  },
  mounted() {
    // Outside-click auto collapse (only takes effect when elem.auto is set).
    document.addEventListener('click', this.onDocumentClick);
  },
  beforeUnmount() {
    document.removeEventListener('click', this.onDocumentClick);
  }
};
</script>

