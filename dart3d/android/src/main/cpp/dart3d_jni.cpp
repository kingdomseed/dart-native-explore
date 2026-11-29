// dart3d native→Dart event bridge for Android.
//
// Mirrors Dart3dPlugin.swift on iOS: Dart hands ONE C callback pointer
// to `Dart3dSetDispatcher` at startup (d3DispatcherPointer in
// lib/src/dispatch.dart); native re-reads the slot before every call so
// a stale pointer can never fire after a hot restart. Events carry the
// view's viewId token so one pointer serves every scene view.
//
// The Kotlin side calls nativeFireToDart(); the symbol lookup from Dart
// uses DynamicLibrary.open("libdart3d_jni.so") which resolves to this
// already-loaded library.

#include <jni.h>
#include <stdint.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <atomic>
#include <mutex>
#include <unordered_map>
#include <android/log.h>

#define LOG_TAG "dart3d"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGW(...) __android_log_print(ANDROID_LOG_WARN, LOG_TAG, __VA_ARGS__)

// void (*)(int64_t viewId, int32_t type, const char* utf8Payload)
typedef void (*D3DispatchFn)(int64_t, int32_t, const char*);
// uint64_t DN_IsolateGen() — libdartnative_android's isolate generation,
// bumped before the old isolate dies on hot restart.
typedef uint64_t (*D3IsolateGenFn)();

static D3DispatchFn g_dispatch = nullptr;
static uint64_t g_dispatchGen = 0;

static D3IsolateGenFn isolateGen() {
    static D3IsolateGenFn fn = []() -> D3IsolateGenFn {
        // On Android API 23+, System.loadLibrary keeps symbols out of
        // RTLD_DEFAULT, so look up libdartnative_android.so by name first.
        void* lib = dlopen("libdartnative_android.so", RTLD_NOW | RTLD_NOLOAD);
        if (lib) {
            if (auto sym = (D3IsolateGenFn)dlsym(lib, "DN_IsolateGen")) {
                return sym;
            }
        }
        return (D3IsolateGenFn)dlsym(RTLD_DEFAULT, "DN_IsolateGen");
    }();
    return fn;
}

// Called by Dart's FFI layer (ffi_bindings.dart). Plain C symbol so
// dlsym finds it — same contract as iOS.
extern "C" JNIEXPORT void JNICALL
Dart3dSetDispatcher(int64_t fnPtr) {
    g_dispatch = reinterpret_cast<D3DispatchFn>(fnPtr);
    // Capture the generation WITH the pointer: the trampoline it names
    // dies with the isolate that registered it.
    D3IsolateGenFn gen = isolateGen();
    g_dispatchGen = gen ? gen() : 0;
    LOGI("Dart3dSetDispatcher: slot %s", fnPtr ? "armed" : "cleared");
}

// W30 Filament backend pref. The app's Dart side writes it through
// Dart3dSetBackend during boot (before any view exists); Dart3dView
// reads it once at Engine construction via the JNI getter below.
// Values: 0 = auto, 1 = force OpenGL, 2 = force Vulkan.
static std::atomic<int32_t> g_backendPref{0};

extern "C" JNIEXPORT void JNICALL
Dart3dSetBackend(int32_t pref) {
    g_backendPref.store(pref);
    LOGI("Dart3dSetBackend: %d", pref);
}

extern "C" JNIEXPORT jint JNICALL
Java_com_jasonholtdigital_dart3d_Dart3dJni_nativeBackendPref(
        JNIEnv*, jclass) {
    return g_backendPref.load();
}

extern "C" JNIEXPORT void JNICALL
Java_com_jasonholtdigital_dart3d_Dart3dJni_nativeFireToDart(
        JNIEnv* env, jclass, jlong token, jint type, jstring payload) {
    D3DispatchFn fn = g_dispatch;   // re-read every call: hot-restart safe
    if (!fn) {
        LOGW("fireToDart dropped (no dispatcher): type=%d", type);
        return;
    }
    D3IsolateGenFn gen = isolateGen();
    if (gen && gen() != g_dispatchGen) {
        LOGW("fireToDart dropped (stale isolate generation): type=%d",
            type);
        return;
    }
    const char* utf = env->GetStringUTFChars(payload, nullptr);
    fn(token, type, utf);
    env->ReleaseStringUTFChars(payload, utf);
}

// ------------------------------------------------------------------
// W21 KTX2 decode via gltfio's Ktx2Provider.
//
// The pinned Filament (1.77.3) ships no Java-side standalone KTX2
// reader — filament-utils only exposes KTX1Loader, and gltfio's Java
// ResourceLoader decodes KTX2 solely into FilamentAsset members. The
// native side is reachable though: libgltfio-jni.so exports
// filament::gltfio::createKtx2Provider(Engine*), which wraps the same
// ktxreader::Ktx2Reader glTF loading uses, and libgltfio-jni.so
// DT_NEEDEDs the same libfilament-jni.so the Java Engine wraps — so
// Engine*/Texture* pointers round-trip between the Java objects and
// the provider. We dlsym the factory, drive
// pushTexture → waitForCompletion → updateQueue → popTexture on the
// Filament thread, and hand the Texture* back to Kotlin, which wraps
// it in com.google.android.filament.Texture's public (long) ctor.
//
// The class declaration below mirrors filament 1.77.3's
// libs/gltfio/include/gltfio/TextureProvider.h verbatim — vtable order
// is contractual. Never instantiate or subclass it; calls go through
// the provider's own vtable.

namespace filament { class Engine; class Texture; }
namespace filament { namespace gltfio {

class TextureProvider {
public:
    using Texture = filament::Texture;
    enum class TextureFlags : uint64_t { NONE = 0, sRGB = 1 << 0 };
    virtual Texture* pushTexture(const uint8_t* data, size_t byteCount,
            const char* mimeType, TextureFlags flags) = 0;
    virtual Texture* popTexture() = 0;
    virtual void updateQueue() = 0;
    virtual const char* getPushMessage() const = 0;
    virtual const char* getPopMessage() const = 0;
    virtual void waitForCompletion() = 0;
    virtual void cancelDecoding() = 0;
    virtual size_t getPushedCount() const = 0;
    virtual size_t getPoppedCount() const = 0;
    virtual size_t getDecodedCount() const = 0;
    virtual ~TextureProvider() = default;
};

}} // namespace filament::gltfio

typedef filament::gltfio::TextureProvider* (*CreateKtx2ProviderFn)(
    filament::Engine*);
// Engine::destroy(const Texture*) — a plain member function; on the
// Itanium ABI it is just a function taking `this` first.
typedef void (*DestroyTextureFn)(filament::Engine*,
    const filament::Texture*);

// One provider per live Engine. A provider holds a reference to the
// Engine it was created with, so its lifetime is tied to that Engine
// explicitly: Dart3dView calls nKtx2Release BEFORE engine.destroy(),
// which deletes the provider while its Engine is still valid. Keying
// by Engine* is safe only because release always precedes destroy — a
// later Engine that reuses the address finds no stale entry.
static std::mutex g_ktx2Mutex;
static std::unordered_map<filament::Engine*,
    filament::gltfio::TextureProvider*> g_ktx2Providers;

static void* ktx2Symbol(const char* name) {
    void* sym = dlsym(RTLD_DEFAULT, name);
    if (!sym) {
        // The Kotlin side loadLibrary()s gltfio-jni first, but cover a
        // missed load explicitly (dlopen is a no-op when already
        // mapped into this namespace).
        void* handle = dlopen("libgltfio-jni.so", RTLD_NOW | RTLD_LOCAL);
        if (handle) sym = dlsym(handle, name);
    }
    return sym;
}

static CreateKtx2ProviderFn createKtx2Provider() {
    static CreateKtx2ProviderFn fn = (CreateKtx2ProviderFn)ktx2Symbol(
        "_ZN8filament6gltfio18createKtx2ProviderEPNS_6EngineE");
    return fn;
}

static DestroyTextureFn engineDestroyTexture() {
    static DestroyTextureFn fn = (DestroyTextureFn)dlsym(RTLD_DEFAULT,
        "_ZN8filament6Engine7destroyEPKNS_7TextureE");
    return fn;
}

/**
 * Synchronously transcodes one KTX2 payload to a Filament texture.
 * Returns the native `filament::Texture*` (0 on failure); the Kotlin
 * caller wraps it in `com.google.android.filament.Texture` and owns
 * its engine-side destruction.
 */
extern "C" JNIEXPORT jlong JNICALL
Java_com_jasonholtdigital_dart3d_TextureFactory_nKtx2Decode(
        JNIEnv* env, jobject, jlong nativeEngine, jbyteArray bytes,
        jboolean srgb) {
    auto* engine = reinterpret_cast<filament::Engine*>(nativeEngine);
    if (!engine || !bytes) return 0;
    CreateKtx2ProviderFn create = createKtx2Provider();
    if (!create) {
        LOGW("ktx2: filament::gltfio::createKtx2Provider not found — "
             "is libgltfio-jni.so packaged?");
        return 0;
    }
    jsize len = env->GetArrayLength(bytes);
    if (len <= 0) return 0;

    std::lock_guard<std::mutex> lock(g_ktx2Mutex);
    filament::gltfio::TextureProvider*& slot = g_ktx2Providers[engine];
    if (slot == nullptr) {
        slot = create(engine);
    }
    if (!slot) {
        g_ktx2Providers.erase(engine);
        LOGW("ktx2: createKtx2Provider returned null");
        return 0;
    }
    filament::gltfio::TextureProvider* provider = slot;

    jbyte* data = env->GetByteArrayElements(bytes, nullptr);
    if (!data) return 0;
    filament::Texture* pushed = provider->pushTexture(
        reinterpret_cast<const uint8_t*>(data), (size_t)len,
        "image/ktx2",
        srgb ? filament::gltfio::TextureProvider::TextureFlags::sRGB
             : filament::gltfio::TextureProvider::TextureFlags::NONE);
    env->ReleaseByteArrayElements(bytes, data, JNI_ABORT);
    if (!pushed) {
        const char* msg = provider->getPushMessage();
        LOGW("ktx2: pushTexture failed: %s", msg ? msg : "no message");
        return 0;
    }

    // Transcoding ran on the engine's JobSystem; wait it out, then let
    // updateQueue() perform the Texture::setImage uploads and move the
    // item to the poppable set.
    provider->waitForCompletion();
    filament::Texture* ours = nullptr;
    bool oursComplete = false;
    for (int i = 0; i < 8 && !ours; i++) {
        provider->updateQueue();
        filament::Texture* popped;
        while ((popped = provider->popTexture()) != nullptr) {
            const char* msg = provider->getPopMessage();
            if (popped == pushed) {
                ours = popped;
                oursComplete = (msg == nullptr);
                if (msg) {
                    LOGW("ktx2: transcode incomplete: %s", msg);
                }
            } else {
                // Pushes are mutex-serialized, so a foreign item here is
                // a stale leftover — destroy it through the engine.
                LOGW("ktx2: discarding a stale queue texture (%s)",
                     msg ? msg : "ok");
                DestroyTextureFn destroy = engineDestroyTexture();
                if (destroy) destroy(engine, popped);
            }
        }
    }
    if (!ours) {
        LOGW("ktx2: texture never became poppable");
        return 0;
    }
    if (!oursComplete) {
        DestroyTextureFn destroy = engineDestroyTexture();
        if (destroy) destroy(engine, ours);
        return 0;
    }
    return reinterpret_cast<jlong>(ours);
}

/**
 * Destroys the KTX2 provider created for `nativeEngine`, if any. Must
 * run on the Filament thread while the Engine is still alive (the
 * provider's destructor cancels pending decodes against it) — the
 * Kotlin side calls it immediately before `engine.destroy()`.
 */
extern "C" JNIEXPORT void JNICALL
Java_com_jasonholtdigital_dart3d_TextureFactory_nKtx2Release(
        JNIEnv*, jobject, jlong nativeEngine) {
    auto* engine = reinterpret_cast<filament::Engine*>(nativeEngine);
    filament::gltfio::TextureProvider* provider = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_ktx2Mutex);
        auto it = g_ktx2Providers.find(engine);
        if (it == g_ktx2Providers.end()) return;
        provider = it->second;
        g_ktx2Providers.erase(it);
    }
    if (provider) {
        provider->cancelDecoding();
        delete provider;
        LOGI("ktx2: provider released with its engine");
    }
}

// ------------------------------------------------------------------
// Frame timing via filament::Renderer::getFrameInfoHistory.
//
// FrameInfo and FixedCapacityVector below mirror Filament 1.77.3's
// filament/Renderer.h and utils/FixedCapacityVector.h, so the path
// only exists when the build pins exactly that version
// (D3_FILAMENT_FRAME_INFO, set by CMakeLists.txt from build.gradle's
// filamentVersion). On any other pin it reports unavailable until the
// mirror is re-checked. Only the `dart3d.perf` log lane reads this.

namespace {

#if defined(D3_FILAMENT_FRAME_INFO) && defined(__aarch64__)

struct D3FrameInfo {
    uint32_t frameId;
    int64_t gpuFrameDuration;
    int64_t denoisedGpuFrameDuration;
    int64_t beginFrame;
    int64_t endFrame;
    int64_t backendBeginFrame;
    int64_t backendEndFrame;
    int64_t gpuFrameComplete;
    int64_t vsync;
    int64_t displayPresent;
    int64_t presentDeadline;
    int64_t displayPresentInterval;
    int64_t compositionToPresentLatency;
    int64_t expectedPresentLatency;
    int64_t frameScheduleTime;
};
static_assert(sizeof(D3FrameInfo) == 120, "FrameInfo mirror: 15 x 8 bytes");

typedef void (*OperatorDeleteFn)(void*);

struct FrameInfoApi;
const FrameInfoApi* frameInfoApi();

// Non-trivial destructor: returned through the hidden result pointer,
// as the real FixedCapacityVector is. Filament allocated `data` with
// the operator new inside libfilament-jni.so, so it goes back through
// that library's operator delete.
struct D3FrameInfoVector {
    D3FrameInfo* data = nullptr;
    uint32_t size = 0;
    uint32_t capacity = 0;
    D3FrameInfoVector() = default;
    D3FrameInfoVector(const D3FrameInfoVector&) = delete;
    ~D3FrameInfoVector();
};
static_assert(sizeof(D3FrameInfoVector) == 16, "FixedCapacityVector mirror");

typedef D3FrameInfoVector (*FrameInfoHistoryFn)(const void* renderer,
    size_t historySize);

struct FrameInfoApi {
    FrameInfoHistoryFn history;
    OperatorDeleteFn release;
};

// Both symbols come from libfilament-jni.so itself (never
// RTLD_DEFAULT, which could hand back another library's operator
// delete). Null when either is missing: without the matching
// deallocator the history is not fetched at all.
const FrameInfoApi* frameInfoApi() {
    static const FrameInfoApi* api = []() -> const FrameInfoApi* {
        void* handle = dlopen("libfilament-jni.so", RTLD_NOW | RTLD_LOCAL);
        if (!handle) return nullptr;
        void* history = dlsym(handle,
            "_ZNK8filament8Renderer19getFrameInfoHistoryEm");
        // Filament 1.77.3 hides _ZdlPv in libfilament-jni.so; its
        // __lcxx_override operator new allocates via Bionic malloc@plt,
        // so libc free is the matching deallocator when _ZdlPv is hidden.
        void* release = dlsym(handle, "_ZdlPv");
        if (!release) release = reinterpret_cast<void*>(&::free);
        if (!history || !release) return nullptr;
        static FrameInfoApi resolved;
        resolved.history = (FrameInfoHistoryFn)history;
        resolved.release = (OperatorDeleteFn)release;
        return &resolved;
    }();
    return api;
}

D3FrameInfoVector::~D3FrameInfoVector() {
    if (data) frameInfoApi()->release(data);
}

jint copyFrameInfoHistory(JNIEnv* env, jlong nativeRenderer,
        jlongArray out) {
    const FrameInfoApi* api = frameInfoApi();
    if (!api || !nativeRenderer || !out) return -1;
    jsize capacity = env->GetArrayLength(out) / 4;
    if (capacity <= 0) return 0;
    D3FrameInfoVector history = api->history(
        reinterpret_cast<const void*>(nativeRenderer), (size_t)capacity);
    jsize n = (jsize)history.size < capacity ? (jsize)history.size : capacity;
    for (jsize i = 0; i < n; i++) {
        const D3FrameInfo& f = history.data[i];
        jlong rec[4] = {
            (jlong)f.frameId,
            f.gpuFrameDuration,
            f.backendBeginFrame > 0 && f.backendEndFrame > 0
                ? f.backendEndFrame - f.backendBeginFrame : -1,
            f.beginFrame > 0 && f.endFrame > 0
                ? f.endFrame - f.beginFrame : -1,
        };
        env->SetLongArrayRegion(out, i * 4, 4, rec);
    }
    return n;
}

#else

jint copyFrameInfoHistory(JNIEnv*, jlong, jlongArray) { return -1; }

#endif

} // namespace

/**
 * Copies up to `out.length / 4` frame records, newest first, as
 * `[frameId, gpuNanos, backendNanos, mainNanos]` each. A duration is
 * negative while Filament has no value for it (-1 unsupported, -2
 * pending). Returns the record count, or -1 when the history is
 * unavailable: another Filament version, another ABI, or a missing
 * symbol.
 */
extern "C" JNIEXPORT jint JNICALL
Java_com_jasonholtdigital_dart3d_Dart3dJni_nativeFrameInfoHistory(
        JNIEnv* env, jclass, jlong nativeRenderer, jlongArray out) {
    return copyFrameInfoHistory(env, nativeRenderer, out);
}

// ------------------------------------------------------------------
// E1 GPU instancing: filamat::MaterialBuilder::instanced(bool).
//
// Filament 1.77.3's Java MaterialBuilder omits the `instanced(boolean)`
// wrapper, while libfilamat-jni.so exports the C++ method
// `filamat::MaterialBuilder::instanced(bool)`. Enabling it sets
// `MATERIAL_HAS_INSTANCES` in the compiled material so `getInstanceIndex()`
// is available in shaders alongside `InstanceBuffer` transforms (hybrid
// instancing).

namespace filamat { class MaterialBuilder; }
typedef filamat::MaterialBuilder& (*MaterialBuilderInstancedFn)(
    filamat::MaterialBuilder*, bool);

static MaterialBuilderInstancedFn materialBuilderInstanced() {
    static MaterialBuilderInstancedFn fn = []() -> MaterialBuilderInstancedFn {
        void* sym = dlsym(RTLD_DEFAULT,
            "_ZN7filamat15MaterialBuilder9instancedEb");
        if (!sym) {
            void* handle = dlopen("libfilamat-jni.so", RTLD_NOW | RTLD_LOCAL);
            if (handle) {
                sym = dlsym(handle,
                    "_ZN7filamat15MaterialBuilder9instancedEb");
            }
        }
        return (MaterialBuilderInstancedFn)sym;
    }();
    return fn;
}

extern "C" JNIEXPORT void JNICALL
Java_com_jasonholtdigital_dart3d_Dart3dJni_nativeMaterialBuilderInstanced(
        JNIEnv* env, jclass, jobject builder, jboolean enabled) {
    if (!builder) return;
    MaterialBuilderInstancedFn fn = materialBuilderInstanced();
    if (!fn) {
        LOGW("filamat: MaterialBuilder::instanced(bool) symbol not found");
        return;
    }
    jclass cls = env->GetObjectClass(builder);
    jfieldID fid = env->GetFieldID(cls, "mNativeObject", "J");
    if (!fid) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        LOGW("filamat: MaterialBuilder.mNativeObject field not found");
        return;
    }
    jlong nativeObj = env->GetLongField(builder, fid);
    if (nativeObj != 0) {
        fn(reinterpret_cast<filamat::MaterialBuilder*>(nativeObj),
           enabled == JNI_TRUE);
    }
}
