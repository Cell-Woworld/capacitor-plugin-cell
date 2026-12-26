<template>
  <div v-if="layout && layout.length > 0">
    <div v-for="item in layout" :key="item.id">
      <component
        v-if="item.component !== 'Dialog' || !item.invisible || item.invisible == 'false' || item.invisible == '0'"
        v-show="!item.invisible || item.invisible == 'false' || item.invisible == '0'"
        :is="item.component"
        :elem="item"
        :id="item.id"
        :key="item.alt ? item.alt : item.id"
        :ref="item.id"
        :class="item.class"
        :style="item.style"
        :color="item.color"
        :height="item.height"
        :width="item.width"
        :float="item.float"
        :src="item.src"
        :contain="item.contain"
        :label="item.label"
        :type="item.type"
        :max="item.max"
        :min="item.min"
        :step="item.step"
        :modelValue="item.value"
        :name="item.name"
        :readonly="item.readonly"
        :items="item.items"
        v-on:click="handleClick(item)"
      >{{ item.content }}</component>
    </div>
  </div>
</template>

<script lang="ts">
import { defineComponent, getCurrentInstance, watch, PropType } from 'vue';
import * as vuetifyComponents from 'vuetify/components';

import Container from '@/components/Section/Container.vue';
import Section from '@/components/Section/Section.vue';
import GridSection from '@/components/Section/GridSection.vue';
import Section_L1 from '@/components/Section/Section_L1.vue';
import Section_L2 from '@/components/Section/Section_L2.vue';
import Section_L3 from '@/components/Section/Section_L3.vue';
import SplitContainer from '@/components/Section/SplitContainer.vue';
import Footer from '@/components/Footer/Footer.vue';
import Dialog from '@/components/Dialog/Dialog.vue';
import BdDialog from '@/components/Dialog/BdDialog.vue';
import DialogCard from '@/components/Card/DialogCard.vue';
import CarouselCard from '@/components/Card/CarouselCard.vue';
import ListCard from '@/components/Card/ListCard.vue';
import TabCard from '@/components/Card/TabCard.vue';
import Tabs from '@/components/Tabs/Tabs.vue';
import VeriCode from '@/components/VeriCode/VeriCode.vue';
import BottomNavigation from '@/components/Navigation/BottomNavigation.vue';
import NavigationDrawer from '@/components/Navigation/NavigationDrawer.vue';
import FabMenu from '@/components/Menu/FabMenu.vue';
import CircleMenu from '@/components/Menu/CircleMenu.vue';
import DatePicker from '@/components/DatePicker/DatePicker.vue';
import DatePickerOnly from '@/components/DatePicker/DatePickerOnly.vue';
import TimePicker from '@/components/TimePicker/TimePicker.vue';
import IconButton from '@/components/Button/IconButton.vue';
import SoftButton from '@/components/Button/SoftButton.vue';
import Chip from '@/components/Button/Chip.vue';
import CardCarousel from '@/components/Carousel/CardCarousel.vue';
import TreeView from '@/components/Tree/TreeView.vue';
import Editable_DataTable from '@/components/DataTable/Editable_DataTable.vue';
import LabelledDataTable from '@/components/DataTable/LabelledDataTable.vue';
import DataTable from '@/components/DataTable/DataTable.vue';
import List from '@/components/List/List.vue';
import ExpansionList from '@/components/List/ExpansionList.vue';
import CardList from '@/components/List/CardList.vue';
import hRefImg from '@/components/Image/hRefImg.vue';
import YesNo from '@/components/Question/YesNo.vue';
import OK from '@/components/Question/OK.vue';
import LeafletMap from '@/components/Map/LeafletMap.vue';

export default defineComponent({
  name: 'CellRenderer',
  components: {
    ...vuetifyComponents,
    Container,
    Section,
    GridSection,
    Section_L1,
    Section_L2,
    Section_L3,
    SplitContainer,
    Footer,
    Dialog,
    BdDialog,
    DialogCard,
    CarouselCard,
    ListCard,
    TabCard,
    Tabs,
    VeriCode,
    BottomNavigation,
    NavigationDrawer,
    FabMenu,
    CircleMenu,
    DatePicker,
    DatePickerOnly,
    TimePicker,
    IconButton,
    SoftButton,
    Chip,
    CardCarousel,
    TreeView,
    Editable_DataTable,
    LabelledDataTable,
    DataTable,
    List,
    ExpansionList,
    CardList,
    hRefImg,
    YesNo,
    OK,
    LeafletMap
  },
  props: {
    layout: {
      type: Array as PropType<any[]>,
      required: true
    },
    methodList: {
      type: Array as PropType<any[]>,
      default: () => []
    },
    userData: {
      type: [Object, String] as PropType<any>,
      default: null
    }
  },
  setup(props) {
    const instance = getCurrentInstance();
    if (instance) {
      const rootProxy = instance.root.proxy as any;
      
      // Initialize rootProxy properties if they are not exposed, 
      // ensuring backward compatibility with Vue 2 components relying on this.$root.methodList/userData.
      /*
      try {
        if (!('methodList' in rootProxy) || rootProxy.methodList === undefined) {
          Object.defineProperty(rootProxy, 'methodList', {
            value: props.methodList || [],
            writable: true,
            configurable: true
          });
        }
        if (!('userData' in rootProxy) || rootProxy.userData === undefined) {
          Object.defineProperty(rootProxy, 'userData', {
            value: props.userData || null,
            writable: true,
            configurable: true
          });
        }
      } catch (err) {
        console.warn('[CellRenderer] Failed to define initial properties on rootProxy:', err);
      }
      */

      const safeAssignToRoot = (key: string, value: any) => {
        if (!rootProxy) return;
        try {
          if (rootProxy[key] !== value) {
            const rootInstance = instance.root as any;
            // If the root component uses script setup and exposes the variable,
            // mutate its setupState reactive reference directly to avoid proxy setter issues.
            if (rootInstance.setupState && rootInstance.setupState[key] !== undefined) {
              const rawState = rootInstance.setupState[key];
              if (rawState && typeof rawState === 'object' && '__v_isRef' in rawState) {
                rawState.value = value;
              } else {
                rootInstance.setupState[key] = value;
              }
            } else {
              rootProxy[key] = value;
            }
          }
        } catch (e) {
          // Fallback to redefining the property on rootProxy if standard assignment fails.
          try {
            Object.defineProperty(rootProxy, key, {
              value: value,
              writable: true,
              configurable: true
            });
          } catch (err) {
            console.warn(`[CellRenderer] Failed to sync ${key} to rootProxy:`, err);
          }
        }
      };

      // Removed watch blocks that write back to rootProxy, as this causes <script setup> mutation warnings
      // and is unnecessary since App.vue manages this state.
    }

    const handleClick = (item: any) => {
      console.log(`Handling click event for item ID: ${item.id}`);
      if (window.WsClient) {
        window.WsClient.PacketOut("Generic.Client.Clicked", { id: item.id });
      }
    };

    return {
      handleClick
    };
  }
});
</script>
