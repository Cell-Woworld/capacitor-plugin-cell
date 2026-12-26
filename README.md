# capacitor-plugin-cell

Cell Core Capacitor Plugin

## Install

To use npm

```bash
npm install capacitor-plugin-cell
```

To use yarn

```bash
yarn add capacitor-plugin-cell
```

Sync native files

```bash
npx cap sync
```

## API

<docgen-index>

* [`initialize(...)`](#initialize)
* [`packetOut(...)`](#packetout)
* [`destroy()`](#destroy)
* [`startForegroundService()`](#startforegroundservice)
* [`stopForegroundService()`](#stopforegroundservice)
* [`startRecording()`](#startrecording)
* [`stopRecording()`](#stoprecording)
* [`requestMicPermission()`](#requestmicpermission)
* [`speechRecognize(...)`](#speechrecognize)
* [`addListener('packetIn', ...)`](#addlistenerpacketin-)
* [Interfaces](#interfaces)

</docgen-index>

<docgen-api>
<!--Update the source file JSDoc comments and rerun docgen to update the docs below-->

### initialize(...)

```typescript
initialize(options: { path?: string; }) => Promise<void>
```

| Param         | Type                            |
| ------------- | ------------------------------- |
| **`options`** | <code>{ path?: string; }</code> |

--------------------


### packetOut(...)

```typescript
packetOut(options: { name: string; payload: string; }) => Promise<void>
```

| Param         | Type                                            |
| ------------- | ----------------------------------------------- |
| **`options`** | <code>{ name: string; payload: string; }</code> |

--------------------


### destroy()

```typescript
destroy() => Promise<void>
```

--------------------


### startForegroundService()

```typescript
startForegroundService() => Promise<void>
```

--------------------


### stopForegroundService()

```typescript
stopForegroundService() => Promise<void>
```

--------------------


### startRecording()

```typescript
startRecording() => Promise<StartRecordingResult>
```

**Returns:** <code>Promise&lt;<a href="#startrecordingresult">StartRecordingResult</a>&gt;</code>

--------------------


### stopRecording()

```typescript
stopRecording() => Promise<StopRecordingResult>
```

**Returns:** <code>Promise&lt;<a href="#stoprecordingresult">StopRecordingResult</a>&gt;</code>

--------------------


### requestMicPermission()

```typescript
requestMicPermission() => Promise<{ granted: boolean; }>
```

**Returns:** <code>Promise&lt;{ granted: boolean; }&gt;</code>

--------------------


### speechRecognize(...)

```typescript
speechRecognize(options: SpeechRecognizeOptions) => Promise<SpeechRecognizeResult>
```

| Param         | Type                                                                      |
| ------------- | ------------------------------------------------------------------------- |
| **`options`** | <code><a href="#speechrecognizeoptions">SpeechRecognizeOptions</a></code> |

**Returns:** <code>Promise&lt;<a href="#speechrecognizeresult">SpeechRecognizeResult</a>&gt;</code>

--------------------


### addListener('packetIn', ...)

```typescript
addListener(eventName: 'packetIn', listenerFunc: (event: PacketInEvent) => void) => Promise<PluginListenerHandle>
```

| Param              | Type                                                                        |
| ------------------ | --------------------------------------------------------------------------- |
| **`eventName`**    | <code>'packetIn'</code>                                                     |
| **`listenerFunc`** | <code>(event: <a href="#packetinevent">PacketInEvent</a>) =&gt; void</code> |

**Returns:** <code>Promise&lt;<a href="#pluginlistenerhandle">PluginListenerHandle</a>&gt;</code>

--------------------


### Interfaces


#### StartRecordingResult


#### StopRecordingResult

| Prop            | Type                  | Description                             |
| --------------- | --------------------- | --------------------------------------- |
| **`audioData`** | <code>number[]</code> | Captured PCM float samples (16kHz mono) |


#### SpeechRecognizeResult

| Prop       | Type                | Description                              |
| ---------- | ------------------- | ---------------------------------------- |
| **`text`** | <code>string</code> | Transcribed text from speech recognition |


#### SpeechRecognizeOptions

| Prop                  | Type                | Description                                |
| --------------------- | ------------------- | ------------------------------------------ |
| **`lang`**            | <code>string</code> | BCP 47 language tag, e.g. 'zh-TW', 'en-US' |
| **`durationMs`**      | <code>number</code> | Maximum duration in ms (default 4000)      |
| **`speakDurationMs`** | <code>number</code> |                                            |


#### PluginListenerHandle

| Prop         | Type                                      |
| ------------ | ----------------------------------------- |
| **`remove`** | <code>() =&gt; Promise&lt;void&gt;</code> |


#### PacketInEvent

| Prop          | Type                |
| ------------- | ------------------- |
| **`name`**    | <code>string</code> |
| **`payload`** | <code>string</code> |

</docgen-api>

## UI Helpers (cell-ui)

The `@biocellframework/cell-ui` package provides utility functions to help encapsulate and validate UI component input data.

### Example Usage

```javascript
import { validateInAllFields, collectAllValues, checkBoundary } from '@biocellframework/cell-ui';

// Example: Handling a form submission click event
var Section_handleClick = function (item) {
  if (!window.WsClient.proto_root_) return;

  // 1. Validate required fields
  let elemPairs = [
    { title: "Username", content: this.$refs.input_username[0].modelValue },
    { title: "Email", content: this.$refs.input_email[0].modelValue }
  ];
  
  if (!validateInAllFields(elemPairs, this.$root.$children[0].$refs.app_dialog_messagebox[0])) {
    return; // Stop if validation fails
  }

  // 2. Collect all values from the UI group
  let payload = {};
  let keymap = {
    "input_username": "username",
    "input_email": "email"
  };
  
  collectAllValues(this, payload, keymap);

  // 3. Enforce maximum string length boundaries
  let boundaryMap = {
    "username": { length: 20 },
    "email": { length: 50 }
  };
  
  checkBoundary(payload, boundaryMap);

  // 4. Send the encapsulated JSON object to the kernel
  let _ui_event = {
    id: item.id,
    fields: payload
  };
  
  window.WsClient.PacketOut("Member.Client.Submit", _ui_event);
};

// Bind to Vue component context
var Section_handleClick = Section_handleClick.bind(this);
Section_handleClick(item);
```
