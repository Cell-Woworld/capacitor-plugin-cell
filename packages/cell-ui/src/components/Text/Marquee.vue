<template>
  <!-- Mode: rapid 3D card roll (!smooth) -->
  <div
    v-if="!m.smooth"
    v-on:click="handleClick"
    v-on:change="handleChanged"
    :style="outerStyle"
    class="marquee-container"
    @mouseenter="onMouseEnter"
    @mouseleave="onMouseLeave"
  >
    <div class="marquee-card-stage">
      <Transition :name="transitionName">
        <div
          v-if="hasItem"
          :key="currentIndex"
          class="marquee-card-item"
          :style="itemStyle(currentItem)"
        >
          <img
            :src="currentItem.src"
            :alt="currentItem.alt"
            :style="{ width: currentItem.width, height: currentItem.height }"
            v-if="currentItem.src"
          />
          <i
            v-if="currentItem.icon"
            :class="'mdi ' + currentItem.icon"
            :style="'margin-right:6px;font-size:larger;color:' + currentItem.color"
          ></i>
          <span :style="'color:' + (currentItem.color2 || 'inherit') + ';'">
            {{ currentItem.content }}
          </span>
        </div>
      </Transition>
    </div>
  </div>

  <!-- Mode: continuous smooth marquee -->
  <div
    v-else
    v-on:click="handleClick"
    v-on:change="handleChanged"
    :style="outerStyle"
    class="marquee-container"
    @mouseenter="onMouseEnter"
    @mouseleave="onMouseLeave"
  >
    <div class="marquee-track" :style="trackStyle">
      <div class="marquee-content" ref="contentRef" :style="contentStyle">
        <div v-for="item in elem.items" :key="item.id" :style="itemStyle(item)">
          <img
            :src="item.src"
            :alt="item.alt"
            :style="{ width: item.width, height: item.height }"
            v-if="item.src"
          />
          <i
            v-if="item.icon"
            :class="'mdi ' + item.icon"
            :style="'margin-right:6px;font-size:larger;color:' + item.color"></i>
          <span :style="'color:' + (item.color2 || 'inherit') + ';'">
            {{ item.content }}
          </span>
          <v-divider v-if="elem.marquee && elem.marquee.divider" class="divider" />
        </div>
      </div>
      <div v-if="cloned" class="marquee-content" aria-hidden="true" :style="contentStyle">
        <div v-for="item in elem.items" :key="'clone-' + item.id" :style="itemStyle(item)">
          <img
            :src="item.src"
            :alt="item.alt"
            :style="{ width: item.width, height: item.height }"
            v-if="item.src"
          />
          <i
            v-if="item.icon"
            :class="'mdi ' + item.icon"
            :style="'margin-right:6px;font-size:larger;color:' + item.color"></i>
          <span :style="'color:' + (item.color2 || 'inherit') + ';'">
            {{ item.content }}
          </span>
          <v-divider v-if="elem.marquee && elem.marquee.divider" class="divider" />
        </div>
      </div>
    </div>
  </div>
</template>

<script>
export default {
  name: "Marquee",
  props: {
    elem: {
      type: Object,
      default: () => ({})
    }
  },
  data() {
    return {
      isPaused: false,
      paused: false,
      shouldAnimate: false,
      cloned: false,
      currentIndex: 0,
      _cardTimer: null,
      _resizeObserver: null,
    };
  },
  watch: {
    'elem.items': {
      handler(newItems) {
        if (!newItems || !newItems.length) {
          this.currentIndex = 0;
        } else if (this.currentIndex >= newItems.length) {
          this.currentIndex = 0;
        }
        if (!this.m.smooth) {
          this.startCardTimer();
        } else {
          this.$nextTick(() => this.checkOverflow());
        }
      },
      deep: true
    },
    'elem.marquee.duration'() {
      if (!this.m.smooth) {
        this.startCardTimer();
      }
    },
    'elem.marquee.pause'(val) {
      this.isPaused = !!val;
    }
  },
  mounted() {
    const m = this.elem.marquee || {};
    this.isPaused = !!m.pause;
    this._injectRollStyles();
    if (m.smooth !== true) {
      this.startCardTimer();
      return;
    }
    this.checkOverflow();
    this._injectKeyframes();
    if (this._resizeObserver) return;
    this._resizeObserver = new ResizeObserver(() => this.checkOverflow());
    this._resizeObserver.observe(this.$el);
  },
  beforeUnmount() {
    if (this._resizeObserver) {
      this._resizeObserver.disconnect();
      this._resizeObserver = null;
    }
    if (this._cardTimer) {
      clearInterval(this._cardTimer);
      this._cardTimer = null;
    }
  },
  computed: {
    m() {
      return this.elem.marquee || {};
    },
    hasItem() {
      const items = this.elem.items || [];
      return items.length > 0;
    },
    currentItem() {
      const items = this.elem.items || [];
      if (!items.length) return {};
      const idx = this.currentIndex % items.length;
      return items[idx] || {};
    },
    effectivePaused() {
      return this.isPaused || this.paused;
    },
    transitionName() {
      return this.m.vertical ? 'card-roll-vertical' : 'card-roll-horizontal';
    },
    loopCount() {
      const loop = this.m.loop;
      if (loop === undefined || loop === null || loop === 0) return 'infinite';
      return loop;
    },
    animationName() {
      if (this.m.vertical) return 'marquee-up';
      return 'marquee-left';
    },
    duration() {
      return this.m.duration || 10;
    },
    outerStyle() {
      const s = this.elem.style || '';
      return s + ';overflow:hidden;position:relative;';
    },
    contentStyle() {
      const vertical = this.m.vertical ? 'flex-direction:column;' : '';
      const wrap = (this.m.wordWrap && this.m.vertical) ? 'width:100%;align-items:stretch;' : '';
      return vertical + wrap;
    },
    trackStyle() {
      const dur = this.duration + 's';
      const delay = (this.m.delay || 0) + 's';
      const dir = this.m.reverse ? 'reverse' : 'normal';
      const playState = this.effectivePaused ? 'paused' : 'running';
      const iteration = this.shouldAnimate ? this.loopCount : 1;
      const wrap = this.m.wordWrap && this.m.vertical;
      const base = 'display:flex;flex-wrap:nowrap;' + (wrap ? 'width:100%;' : 'width:max-content;');
      const vertical = this.m.vertical
        ? 'flex-direction:column;'
        : '';
      return base + vertical +
        'animation-name:' + this.animationName + ';' +
        'animation-duration:' + dur + ';' +
        'animation-timing-function:linear;' +
        'animation-delay:' + delay + ';' +
        'animation-iteration-count:' + iteration + ';' +
        'animation-direction:' + dir + ';' +
        'animation-play-state:' + playState + ';' +
        'will-change:transform;';
    },
  },
  methods: {
    startCardTimer() {
      const m = this.elem.marquee || {};
      const dur = Math.max((m.duration || 3) * 1000, 1500);
      if (this._cardTimer) {
        clearInterval(this._cardTimer);
        this._cardTimer = null;
      }
      const items = this.elem.items || [];
      if (items.length <= 1) return;

      this._cardTimer = setInterval(() => {
        if (this.effectivePaused) return;
        const currentItems = this.elem.items || [];
        if (currentItems.length <= 1) return;
        this.currentIndex = (this.currentIndex + 1) % currentItems.length;
      }, dur);
    },
    itemStyle(item) {
      if (!item) return '';
      const s = item.style || '';
      if (this.m.wordWrap && this.m.vertical) {
        return s + ';white-space:normal;word-wrap:break-word;line-height:1.3;';
      }
      return s;
    },
    _injectKeyframes() {
      if (document.getElementById('marquee-keyframes')) return;
      const style = document.createElement('style');
      style.id = 'marquee-keyframes';
      style.textContent = '@keyframes marquee-left{0%{transform:translateX(0)}100%{transform:translateX(-50%)}}@keyframes marquee-up{0%{transform:translateY(0)}100%{transform:translateY(-50%)}}';
      document.head.appendChild(style);
    },
    _injectRollStyles() {
      if (document.getElementById('marquee-roll-styles')) return;
      const style = document.createElement('style');
      style.id = 'marquee-roll-styles';
      style.textContent = `
        .marquee-card-stage {
          position: relative;
          width: 100%;
          height: 100%;
          display: flex;
          align-items: center;
          perspective: 400px;
          overflow: hidden;
        }
        .marquee-card-item {
          position: absolute;
          top: 0;
          left: 0;
          width: 100%;
          height: 100%;
          display: flex;
          align-items: center;
          white-space: nowrap;
          transform-style: preserve-3d;
          backface-visibility: hidden;
          will-change: transform, opacity;
        }
        .card-roll-vertical-enter-active,
        .card-roll-vertical-leave-active {
          transition: transform 0.65s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.5s ease !important;
        }
        .card-roll-vertical-enter-from {
          opacity: 0 !important;
          transform: translateY(100%) scale(0.85) rotateX(-35deg) !important;
        }
        .card-roll-vertical-enter-to {
          opacity: 1 !important;
          transform: translateY(0) scale(1) rotateX(0deg) !important;
        }
        .card-roll-vertical-leave-from {
          opacity: 1 !important;
          transform: translateY(0) scale(1) rotateX(0deg) !important;
        }
        .card-roll-vertical-leave-to {
          opacity: 0 !important;
          transform: translateY(-100%) scale(0.85) rotateX(35deg) !important;
        }
        .card-roll-horizontal-enter-active,
        .card-roll-horizontal-leave-active {
          transition: transform 0.65s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.5s ease !important;
        }
        .card-roll-horizontal-enter-from {
          opacity: 0 !important;
          transform: translateX(100%) scale(0.85) rotateY(25deg) !important;
        }
        .card-roll-horizontal-enter-to {
          opacity: 1 !important;
          transform: translateX(0) scale(1) rotateY(0deg) !important;
        }
        .card-roll-horizontal-leave-from {
          opacity: 1 !important;
          transform: translateX(0) rotateY(0deg) !important;
        }
        .card-roll-horizontal-leave-to {
          opacity: 0 !important;
          transform: translateX(-100%) scale(0.85) rotateY(-25deg) !important;
        }
      `;
      document.head.appendChild(style);
    },
    handleClick(event) {
      this.$emit('click', event);
      if (this.m.pauseOnClick) {
        this.paused = !this.paused;
      }
    },
    handleChanged(event) {
      this.$emit('change', event);
    },
    onMouseEnter() {
      if (this.m.pauseOnHover) {
        this.paused = true;
      }
    },
    onMouseLeave() {
      if (this.m.pauseOnHover) {
        this.paused = false;
      }
    },
    checkOverflow() {
      if (!this.m.animateOnOverflowOnly) {
        this.shouldAnimate = true;
        this.cloned = !!this.m.clone;
        return;
      }
      const el = this.$refs.contentRef;
      if (!el) return;
      const overflows = this.m.vertical
        ? el.scrollHeight > this.$el.clientHeight
        : el.scrollWidth > this.$el.clientWidth;
      this.shouldAnimate = overflows;
      if (overflows && this.m.clone) {
        this.cloned = true;
      }
    },
  },
};
</script>

<style scoped>
.marquee-container {
  box-sizing: border-box;
}

.marquee-track {
  width: 100%;
}

.marquee-content {
  display: flex;
  flex-wrap: nowrap;
  align-items: center;
}

.divider {
  border-width: thin;
  border-style: dashed !important;
  margin: 0 8px;
  flex-shrink: 0;
}

.marquee-card-stage {
  position: relative;
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  perspective: 400px;
  overflow: hidden;
}

.marquee-card-item {
  position: absolute;
  top: 0;
  left: 0;
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  white-space: nowrap;
  transform-style: preserve-3d;
  backface-visibility: hidden;
  will-change: transform, opacity;
}

/* Vertical 3D card roll transition */
.card-roll-vertical-enter-active,
.card-roll-vertical-leave-active {
  transition: transform 0.65s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.5s ease;
}

.card-roll-vertical-enter-from {
  opacity: 0;
  transform: translateY(100%) scale(0.85) rotateX(-35deg);
}

.card-roll-vertical-enter-to {
  opacity: 1;
  transform: translateY(0) scale(1) rotateX(0deg);
}

.card-roll-vertical-leave-from {
  opacity: 1;
  transform: translateY(0) scale(1) rotateX(0deg);
}

.card-roll-vertical-leave-to {
  opacity: 0;
  transform: translateY(-100%) scale(0.85) rotateX(35deg);
}

/* Horizontal 3D card roll transition */
.card-roll-horizontal-enter-active,
.card-roll-horizontal-leave-active {
  transition: transform 0.65s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.5s ease;
}

.card-roll-horizontal-enter-from {
  opacity: 0;
  transform: translateX(100%) scale(0.85) rotateY(25deg);
}

.card-roll-horizontal-enter-to {
  opacity: 1;
  transform: translateX(0) scale(1) rotateY(0deg);
}

.card-roll-horizontal-leave-from {
  opacity: 1;
  transform: translateX(0) scale(1) rotateY(0deg);
}

.card-roll-horizontal-leave-to {
  opacity: 0;
  transform: translateX(-100%) scale(0.85) rotateY(-25deg);
}
</style>
