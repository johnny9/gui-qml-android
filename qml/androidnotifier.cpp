// Copyright (c) 2023-present The Bitcoin Core developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <qml/androidnotifier.h>
#include <qml/quithandler.h>

#include <jni.h>

#include <mutex>

extern "C" {
JNIEXPORT jboolean JNICALL Java_io_github_johnny9_bitcoincore_BitcoinQtService_register(JNIEnv* env, jobject obj);
JNIEXPORT void JNICALL Java_io_github_johnny9_bitcoincore_BitcoinQtService_unregister(JNIEnv* env, jobject obj);
JNIEXPORT void JNICALL Java_io_github_johnny9_bitcoincore_BitcoinQtService_requestShutdown(JNIEnv* env, jobject obj);
}

namespace {

std::mutex g_jni_mutex;
JavaVM* g_vm{nullptr};
jobject g_obj{nullptr};
QmlQuitHandler* g_quit_handler{nullptr};

class ScopedJNIEnv
{
public:
    explicit ScopedJNIEnv(JavaVM* vm) : m_vm(vm)
    {
        if (!m_vm) return;
        const jint result = m_vm->GetEnv(reinterpret_cast<void**>(&m_env), JNI_VERSION_1_6);
        if (result == JNI_EDETACHED) {
            if (m_vm->AttachCurrentThread(&m_env, nullptr) == JNI_OK) {
                m_attached = true;
            } else {
                m_env = nullptr;
            }
        } else if (result != JNI_OK) {
            m_env = nullptr;
        }
    }

    ~ScopedJNIEnv()
    {
        if (m_attached && m_vm) {
            m_vm->DetachCurrentThread();
        }
    }

    ScopedJNIEnv(const ScopedJNIEnv&) = delete;
    ScopedJNIEnv& operator=(const ScopedJNIEnv&) = delete;

    JNIEnv* get() const { return m_env; }

private:
    JavaVM* m_vm{nullptr};
    JNIEnv* m_env{nullptr};
    bool m_attached{false};
};

template <typename... Args>
void CallServiceVoidMethod(const char* method_name, const char* signature, Args... args)
{
    std::lock_guard<std::mutex> lock(g_jni_mutex);
    if (g_vm == nullptr || g_obj == nullptr) {
        return;
    }

    ScopedJNIEnv scoped_env(g_vm);
    JNIEnv* env = scoped_env.get();
    if (env == nullptr) {
        return;
    }

    jclass clazz = env->GetObjectClass(g_obj);
    if (clazz == nullptr) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        return;
    }

    jmethodID mid = env->GetMethodID(clazz, method_name, signature);
    env->DeleteLocalRef(clazz);
    if (mid == nullptr) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        return;
    }

    env->CallVoidMethod(g_obj, mid, args...);
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
    }
}

} // namespace

JNIEXPORT jboolean JNICALL Java_io_github_johnny9_bitcoincore_BitcoinQtService_register(JNIEnv* env, jobject obj)
{
    if (env == nullptr || obj == nullptr) {
        return JNI_FALSE;
    }

    std::lock_guard<std::mutex> lock(g_jni_mutex);
    if (g_obj != nullptr) {
        env->DeleteGlobalRef(g_obj);
        g_obj = nullptr;
    }

    JavaVM* vm{nullptr};
    if (env->GetJavaVM(&vm) != JNI_OK || vm == nullptr) {
        g_vm = nullptr;
        return JNI_FALSE;
    }

    jobject global_ref = env->NewGlobalRef(obj);
    if (global_ref == nullptr) {
        g_vm = nullptr;
        return JNI_FALSE;
    }

    g_vm = vm;
    g_obj = global_ref;
    return JNI_TRUE;
}

JNIEXPORT void JNICALL Java_io_github_johnny9_bitcoincore_BitcoinQtService_unregister(JNIEnv* env, jobject /*obj*/)
{
    std::lock_guard<std::mutex> lock(g_jni_mutex);
    if (env != nullptr && g_obj != nullptr) {
        env->DeleteGlobalRef(g_obj);
    }
    g_obj = nullptr;
    g_vm = nullptr;
}

JNIEXPORT void JNICALL Java_io_github_johnny9_bitcoincore_BitcoinQtService_requestShutdown(JNIEnv* /*env*/, jobject /*obj*/)
{
    std::lock_guard<std::mutex> lock(g_jni_mutex);
    if (g_quit_handler != nullptr) {
        g_quit_handler->requestQuitFromPlatform();
    }
}

void AndroidNotifier::RegisterQuitHandler(QmlQuitHandler* handler)
{
    std::lock_guard<std::mutex> lock(g_jni_mutex);
    g_quit_handler = handler;
}

AndroidNotifier::AndroidNotifier(const NodeModel& node_model, QObject* parent)
    : QObject(parent),
      m_node_model(node_model)
{
    QObject::connect(&node_model, &NodeModel::blockTipHeightChanged,
                     this, &AndroidNotifier::onBlockTipHeightChanged);
    QObject::connect(&node_model, &NodeModel::numPeersChanged,
                     this, &AndroidNotifier::onNumPeersChanged);
    QObject::connect(&node_model, &NodeModel::pauseChanged,
                     this, &AndroidNotifier::onPausedChanged);
    QObject::connect(&node_model, &NodeModel::verificationProgressChanged,
                     this, &AndroidNotifier::onVerificationProgressChanged);
}

void AndroidNotifier::onBlockTipHeightChanged()
{
    CallServiceVoidMethod("updateBlockTipHeight", "(I)V", static_cast<jint>(m_node_model.blockTipHeight()));
}

void AndroidNotifier::onNumPeersChanged()
{
    CallServiceVoidMethod("updateNumberOfPeers", "(I)V", static_cast<jint>(m_node_model.numPeers()));
}

void AndroidNotifier::onVerificationProgressChanged()
{
    CallServiceVoidMethod("updateVerificationProgress", "(D)V", static_cast<jdouble>(m_node_model.verificationProgress()));
}

void AndroidNotifier::onPausedChanged()
{
    CallServiceVoidMethod("updatePaused", "(Z)V", static_cast<jboolean>(m_node_model.pause() ? JNI_TRUE : JNI_FALSE));
}

void AndroidNotifier::onShutdownStarted()
{
    CallServiceVoidMethod("updateShuttingDown", "()V");
}
