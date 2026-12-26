<template>
  <div
    :key="elem.alt?elem.alt:elem.id"
    :style="elem.style"
    :class="['v-card', elem.class]"
  >
    <component :is="item.component" v-for="item in elem.items"
      v-show="!item.invisible || item.invisible=='false'"
      :elem="item"
      :id="item.id"
      :ref="item.id"
      :key="item.id"
      :class="item.class"
      :style="item.style"
      :color="item.color"
      :height="item.height"
      :width="item.width"
      :size="item.size"
      :float="item.float"
      :src="item.src"
      :alt="item.alt"
      :contain="item.contain"
      :label="item.label" :title="item.title" :subtitle="item.subtitle" :variant="item.variant" :append-icon="item.appendIcon" :clearable="item.clearable" :loading="item.loading" :placeholder="item.placeholder" :active="item.active"
      :type="item.type"
      :max="item.max"
      :min="item.min"
      :step="item.step"
      :name="item.name"
      :readonly="item.readonly"
      :items="item.items"
      :accept="item.accept"
      :multiple="item.multiple"
      :fab="item.fab"
      :icon="item.iconized?item.iconized:item.icon?item.icon:null"
      :dark="item.dark"
      :dense="item.dense"
      :length="item.length"
      @click="handleClick(item)"
      @change="handleChanged([item, $event])"
      @keydown.enter="handleEnter({'event':$event.target.value,'item':item})"
      v-model="item.value"
      :modelValue="item.value"
      hide-details
      :item-props="itemProps"
      :item-value="item.value"
    >{{translateContent(item)}}</component>
  </div>
  <!-- :value="item.value" -->
</template>

<script>
import { withMethodList } from '../../methodDispatch.js';
var defaultMethods = {
  handleClick: function (item) {
    if (window.WsClient.proto_root_ === undefined) {
      window.console.log("protobuf is not ready");
      return;
    }

    var _ui_event;
    switch (item.id) {
      default:
        _ui_event = {
          id: item.id,
        };
        window.WsClient.PacketOut("Generic.Client.Clicked", _ui_event);
        break;
    }
  },
  handleChanged: function (arr) {
    var item = arr[0];
    // var nativeEvent = arr[1];
    if (window.WsClient.proto_root_ === undefined) {
      window.console.log("protobuf is not ready");
      return;
    }
    // var _ui_event;
    switch (item.id) {
      default:
        break;
    }
  },
  handleEnter: function(item) {
    window.console.log(item);
  },
  translateContent: function(item) {
    const DATETIME_RULE = /^\d\d\d\d-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])[T ](0[0-9]|1[0-9]|2[0-3]):([0-9]|[0-5][0-9]):([0-9]|[0-5][0-9])($|Z$| [+-](0[0-9]|1[0-2])\d\d$)/;
    var _content = item.content;
    var _value = item.value;
    if (/^\w*([Dd]ate)(_?)([Tt]ime)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        let validTime = element.match(DATETIME_RULE);
        if (validTime) {
          _content += new Date(element.substr(0,10) + 'T' + element.substr(11,8) + 'Z').toLocaleString().slice(0,-3);
        }
        else {
          _content += element;
        }
      });
      if (item.value && item.value.includes('#') > 0) {
        _value = '';
        item.value.split('#').forEach(element => {
          let validTime = element.match(DATETIME_RULE);
          if (validTime) {
            _value += new Date(element.substr(0,10) + 'T' + element.substr(11,8) + 'Z').toLocaleString().slice(0,-3);
          }
          else {
            _value += element;
          }
        });
        item.value = _value;
      }
    }
    else if (/^\w*([Tt]ime)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        let validTime = element.match(DATETIME_RULE);
        if (validTime) {
          _content += new Date(element.substr(0,10) + 'T' + element.substr(11,8) + 'Z').toLocaleTimeString('en-GB').slice(0,-3);
        }
        else {
          _content += element;
        }
      });
      if (item.value && item.value.includes('#') > 0) {
        _value = '';
        item.value.split('#').forEach(element => {
          let validTime = element.match(DATETIME_RULE);
          if (validTime) {
            _value += new Date(element.substr(0,10) + 'T' + element.substr(11,8) + 'Z').toLocaleTimeString('en-GB').slice(0,-3);
          }
          else {
            _value += element;
          }
        });
        item.value = _value;
      }
    }
    else if (/^\w*([Dd]ate)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
      let validTime = element.match(DATETIME_RULE);
        if (validTime) {
          let _datetime = new Date(element.substr(0,10) + 'T' + element.substr(11,8) + 'Z');
          const [year, month, day] = [_datetime.getFullYear(), _datetime.getMonth() + 1, _datetime.getDate()];
          _content += `${year}/${month}/${day}`;
        }
        else {
          _content += element;
        }
      });
      if (item.value && item.value.includes('#') > 0) {
        _value = '';
        item.value.split('#').forEach(element => {
        let validTime = element.match(DATETIME_RULE);
          if (validTime) {
            let _datetime = new Date(element.substr(0,10) + 'T' + element.substr(11,8) + 'Z');
            const [year, month, day] = [_datetime.getFullYear(), _datetime.getMonth() + 1, _datetime.getDate()];
            _value += `${year}/${month}/${day}`;
          }
          else {
            _value += element;
          }
        });
        item.value = _value;
      }
    }
    else if (/^\w*([Nn]umber)(_?)([Dd]ouble)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        let validNumber = element.match(/^-?\d+\.?\d*$/);
        if (validNumber) {
          _content += (Math.round(parseFloat(element) * 100) / 100).toFixed(2);
        }
        else {
          _content += element;
        }
      });
      if (item.value && item.value.includes('#') > 0) {
        _value = '';
        item.value.split('#').forEach(element => {
          let validNumber = element.match(/^-?\d+\.?\d*$/);
          if (validNumber) {
            _value += Math.round(parseFloat(element) * 100) / 100;
          }
          else {
            _value += element;
          }
        });
        item.value = _value;
      }
    }
    else if (/^\w*([Dd]iscount|[Pp]ercent)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        let validNumber = element.match(/^-?\d+\.?\d*$/);
        if (validNumber) {
          _content += (Math.round(parseFloat(element) * 10000) / 100).toFixed(2) + '%';
        }
        else {
          _content += element;
        }
      });
    }
    else if (/^\w*([Nn]umber)(_?)([Ii]nteger)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        let validNumber = element.match(/^-?\d+\.?\d*$/);
        if (validNumber) {
          _content += Math.round(parseFloat(element));
        }
        else {
          _content += element;
        }
      });
    }
    else if (/^\w*([Pp]ad[Ii]nteger8)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        let validNumber = element.match(/^-?\d+\.?\d*$/);
        if (validNumber) {
          _content += Math.round(parseFloat(element)).toString().padStart(8,0);
        }
        else {
          _content += element;
        }
      });
    }
    else if (/^\w*(JSON|json)2([Ll]ist)\w*$/.test(item.id)) {
      _content = '';
      item.content.split('#').forEach(element => {
        try {
          let _listInJSON = JSON.parse(element);
          Object.entries(_listInJSON).forEach(([key, value]) => {
            if (value)
              _content += key + ' ';
          });
        }
        catch {
          _content += element;
        }
      });
    }
    return _content;
  },
  itemProps: function(item) {
    if (item) {
      return {
        title: item.text,
        value: item.value,
      }
    }
    else {
      return {
        title: '',
        value: '',
      }
    }
  },
};

import * as components from 'vuetify/components'
import Section from "@/components/Section/Section.vue";
import GridSection from "@/components/Section/GridSection.vue";
import SplitContainer from "@/components/Section/SplitContainer.vue";
import DatePicker from "@/components/DatePicker/DatePicker.vue";
import DataTable from "@/components/DataTable/DataTable.vue";
import Editable_DataTable from "@/components/DataTable/Editable_DataTable.vue";
//import Dialog from "@/components/Dialog/Dialog.vue";
// import CardCarousel from "@/components/Carousel/CardCarousel.vue";   //conflict with Section for unknown reason
import Textarea from "@/components/Text/Textarea.vue";
import YesNoWithDescription from "@/components/Question/YesNoWithDescription.vue";
import ExpansionList from "@/components/List/ExpansionList.vue";
// import Card from "@/components/Card/Card.vue";
export default {
  name: "DialogCard",
  components: {
    ...components,
    Section,
    GridSection,
    SplitContainer,
    DatePicker,
    DataTable,
    Editable_DataTable,
    //Dialog,
    // CardCarousel,
    Textarea,
    YesNoWithDescription,
    ExpansionList,
    // Card,
  },
  props: {
    elem: Object,
  },
  data: () => ({
  }),
  methods: withMethodList('DialogCard', defaultMethods),
  mounted() {
  }
};
</script>

<style scoped>
.v-text-field > .v-input__control > .v-input__slot:before {
  border-style: none;
}
</style>