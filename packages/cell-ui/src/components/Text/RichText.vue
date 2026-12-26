<template>
  <div v-html="elem.content"/>
</template>


<script>
export default {
  props: {
    elem: Object
  }
};
</script>
