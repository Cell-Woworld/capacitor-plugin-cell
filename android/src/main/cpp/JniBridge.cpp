#include <jni.h>
#include <android/log.h>
#include <string>
#include <vector>
#include <unistd.h>
#include <sys/stat.h>
#include "IBiomolecule.h"
#include "ICell.h"

#define TAG "CellJniBridge"
#define LOG_I(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)
#define LOG_E(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)

#ifdef STATIC_API
#include "RNA.h"
extern "C" BioSys::RNA* AndroidPathway_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* FileIO_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* Timer_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* VuetifyKits_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* Converter_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* SQLite_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* Barcode_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* Voiceprint_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* FirebasePush_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* TCPsocket_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* RestfulAgent_CreateInstance(BioSys::IBiomolecule* owner);
extern "C" BioSys::RNA* STT_CreateInstance(BioSys::IBiomolecule* owner);
#endif

static JavaVM* g_jvm = nullptr;
static jobject g_plugin_instance = nullptr;
static jmethodID g_on_message_method = nullptr;

USING_BIO_NAMESPACE
static Obj<BioSys::IBiomolecule> g_cell = nullptr;

extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void* reserved) {
    g_jvm = vm;
    LOG_I("JNI_OnLoad called in Capacitor Plugin JniBridge.");
    return JNI_VERSION_1_6;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_biosys_cell_CapacitorPluginPlugin_nativeCreateInstance(JNIEnv *env, jobject thiz, jobject instance, jstring path, jstring assetPath) {
    // Rebind the plugin callback target to the current (possibly new) Activity/WebView.
    // Cell is a process-wide singleton (division_list_/root_division_/all_exit_ are all static),
    // so a second kernel instance must never be created while the process stays alive.
    if (g_plugin_instance) {
        env->DeleteGlobalRef(g_plugin_instance);
        g_plugin_instance = nullptr;
    }
    g_plugin_instance = env->NewGlobalRef(instance);

#ifdef STATIC_API
    BioSys::RNA_Map_["AndroidPathway"] = AndroidPathway_CreateInstance;
    BioSys::RNA_Map_["FileIO"] = FileIO_CreateInstance;
    BioSys::RNA_Map_["Timer"] = Timer_CreateInstance;
    BioSys::RNA_Map_["VuetifyKits"] = VuetifyKits_CreateInstance;
    BioSys::RNA_Map_["Converter"] = Converter_CreateInstance;
    BioSys::RNA_Map_["SQLite"] = SQLite_CreateInstance;
    BioSys::RNA_Map_["Barcode"] = Barcode_CreateInstance;
    BioSys::RNA_Map_["Voiceprint"] = Voiceprint_CreateInstance;
    BioSys::RNA_Map_["FirebasePush"] = FirebasePush_CreateInstance;
    BioSys::RNA_Map_["TCPsocket"] = TCPsocket_CreateInstance;
    BioSys::RNA_Map_["RestfulAgent"] = RestfulAgent_CreateInstance;
    BioSys::RNA_Map_["STT"] = STT_CreateInstance;
    LOG_I("Registered AndroidPathway, FileIO, Timer, VuetifyKits, SQLite to RNA_Map_ statically.");
#endif

    jclass clz = env->GetObjectClass(g_plugin_instance);
    g_on_message_method = env->GetMethodID(clz, "onMessage", "(Ljava/lang/String;[B)V");
    env->DeleteLocalRef(clz);

    // Reuse an existing kernel instance if present (hot restart while the process survives).
    if (g_cell) {
        LOG_I("Reusing existing cell instance (%p), skipping kernel creation.", g_cell.get());
        return 1;
    }

    const char* c_path = env->GetStringUTFChars(path, nullptr);
    const char* c_assetPath = env->GetStringUTFChars(assetPath, nullptr);

    // Change CWD to bin/ to ensure the Android environment behaves exactly like the PC environment.
    // The unzipped asset tree ships without a bin/ directory, so create it on Android — that way
    // CWD always lands on the unzipped root's bin/ (like PC), and relative ..-based targets (e.g.
    // FileIO.Unzip targetDir "..", RestfulAgent download writes, cell_assets_etag.json under
    // bin/) all resolve identically to the PC profile.
    std::string asset_root = std::string(c_assetPath);
    std::string target_dir = asset_root + "/bin";
    if (access(target_dir.c_str(), F_OK) != 0) {
        int mk_res = mkdir(target_dir.c_str(), 0755);
        LOG_I("bin/ not present, mkdir result: %d", mk_res);
    }
    if (access(target_dir.c_str(), F_OK) != 0) {
        target_dir = asset_root + "/app";
        LOG_I("bin/ not creatable, falling back CWD to app/");
    }
    if (access(target_dir.c_str(), F_OK) != 0) {
        target_dir = asset_root;
        LOG_I("app/ not present either, falling back CWD to unzipped root");
    }
    int chdir_res = chdir(target_dir.c_str());
    char cwd[1024];
    getcwd(cwd, sizeof(cwd));
    LOG_I("Changed CWD to: %s, result: %d, actual CWD: %s", target_dir.c_str(), chdir_res, cwd);

    std::string full_input = std::string(c_assetPath) + "/" + c_path;
    LOG_I("Creating cell instance with input: %s", full_input.c_str());

    g_cell = Obj<BioSys::IBiomolecule>((BioSys::IBiomolecule*)Cell_CreateInstance(full_input.c_str()));

    env->ReleaseStringUTFChars(path, c_path);
    env->ReleaseStringUTFChars(assetPath, c_assetPath);

    return 0;
}

extern "C" JNIEXPORT void JNICALL
Java_com_biosys_cell_CapacitorPluginPlugin_nativeSendEvent(JNIEnv *env, jobject thiz, jstring name, jbyteArray payload) {
    if (!g_cell) return;

    const char* c_name = env->GetStringUTFChars(name, nullptr);
    jsize len = env->GetArrayLength(payload);
    jbyte* c_payload = env->GetByteArrayElements(payload, nullptr);

    String payload_str((char*)c_payload, len);
    g_cell->add_event(c_name, payload_str, nullptr);

    env->ReleaseByteArrayElements(payload, c_payload, JNI_ABORT);
    env->ReleaseStringUTFChars(name, c_name);
}

extern "C" JNIEXPORT void JNICALL
Java_com_biosys_cell_CapacitorPluginPlugin_nativeDestroyInstance(JNIEnv *env, jobject thiz) {
    if (g_cell) {
        g_cell->add_event("Bio.Cell.Destroyed", "", nullptr);
        g_cell->do_event("Bio.Cell.WaitApoptosis");
        g_cell.reset();
    }
    if (g_plugin_instance) {
        env->DeleteGlobalRef(g_plugin_instance);
        g_plugin_instance = nullptr;
    }
}

// Called by AndroidPathway RNA (from libAndroidPathway.a)
extern "C" void OnCallbackMessage(const char* name, const char* payload, int payload_size) {
    if (!g_jvm || !g_plugin_instance || !g_on_message_method) {
        LOG_E("Cannot send callback, JNI not initialized properly.");
        return;
    }

    JNIEnv* env = nullptr;
    bool attached = false;
    jint res = g_jvm->GetEnv((void**)&env, JNI_VERSION_1_6);
    if (res != JNI_OK) {
        res = g_jvm->AttachCurrentThread(&env, nullptr);
        if (res != JNI_OK) {
            LOG_E("Failed to AttachCurrentThread");
            return;
        }
        attached = true;
    }

    jstring j_name = env->NewStringUTF(name);
    jbyteArray j_payload = env->NewByteArray(payload_size);
    if (payload_size > 0) {
        env->SetByteArrayRegion(j_payload, 0, payload_size, (const jbyte*)payload);
    }

    env->CallVoidMethod(g_plugin_instance, g_on_message_method, j_name, j_payload);

    env->DeleteLocalRef(j_name);
    env->DeleteLocalRef(j_payload);

    if (attached) {
        g_jvm->DetachCurrentThread();
    }
}
