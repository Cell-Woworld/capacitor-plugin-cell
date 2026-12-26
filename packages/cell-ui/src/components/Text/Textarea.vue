<template>
  <v-textarea
    v-bind="$attrs"
    :model-value="computedValue"
    @update:model-value="onInput"
    v-on:click="handleClick"
    v-on:change="handleChanged"
  >
  </v-textarea>
</template>


<script>
export default {
  name: "Textarea",
  props: {
    elem: Object,
    modelValue: String
  },
  computed: {
    computedValue() {
      // Prioritize modelValue, fall back to elem.value for compatibility
      return this.modelValue !== undefined ? this.modelValue : (this.elem ? this.elem.value : "");
    }
  },
  methods: {
    onInput(val) {
      // Emit the update event for standard Vue 3 v-model
      this.$emit("update:modelValue", val);
      // Synchronize with elem.value for backward compatibility in backend flow
      if (this.elem) {
        this.elem.value = val;
      }
    },
    handleClick: function(event) {
      this.$emit("click", event);
    },
    handleChanged: function(event) {
      this.$emit("change", event);
    }
  }
};
</script>

