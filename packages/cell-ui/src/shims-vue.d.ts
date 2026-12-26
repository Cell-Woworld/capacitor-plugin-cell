declare module '*.vue' {
  import { DefineComponent } from 'vue';
  const component: DefineComponent<{}, {}, any>;
  export default component;
}

interface Window {
  WsClient: any;
  appVersion: any;
  deviceId: any;
  userToken: any;
}
