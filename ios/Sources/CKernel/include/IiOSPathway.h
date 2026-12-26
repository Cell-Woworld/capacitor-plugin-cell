#pragma once

#ifndef __APPLE__
#define _Nonnull
#endif

#ifdef __cplusplus
extern "C" {
#endif

	typedef void(*callback_t)(void* _Nullable target, const char* _Nullable callbackId, const char* _Nullable in_str, const void* _Nullable payload, int payload_size);
	
	int iOSPlugin_CreateInstance(callback_t _Nullable callback, void* _Nullable target, const char* _Nullable callbackId, const char* _Nullable in_str);
	void iOSPlugin_SendEvent(const char* _Nullable name, const void* _Nullable payload, int payload_size);
	void iOSPlugin_Destroy();

#ifdef __cplusplus
} // extern "C"
#endif
