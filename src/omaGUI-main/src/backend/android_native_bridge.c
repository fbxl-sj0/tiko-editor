/* Optional adapter for FreeBASIC Android SDKs predating ScreenControl 19/119.
 * Compiled into the SDK's application glue, never into desktop builds.
 * Captures the public NativeActivity, using native density and Android's visible
 * display frame. The framebuffer remains full size while IME/insets reduce only
 * the usable logical viewport. No private runtime structures are accessed.
 */
#include <android/configuration.h>
#include <android/native_activity.h>
#include <android/native_window.h>
#include <jni.h>
#include <pthread.h>
#include <time.h>

extern void fb_hAndroidSetActivity(ANativeActivity *);
extern ANativeWindow *fb_hAndroidAcquireWindow(unsigned *, int *);
extern void fb_hAndroidSetKeyboardButtonVisible(int);
extern void fb_hAndroidSetKeyboardEnabled(int);
static pthread_mutex_t omagui_activity_lock = PTHREAD_MUTEX_INITIALIZER;
static ANativeActivity *omagui_activity;
static int omagui_ime_visible, omagui_ime_requested;
static double omagui_ime_request_at;
static void omagui_reset_keys(void);
static pthread_key_t omagui_jni_thread_key;
static pthread_once_t omagui_jni_thread_once = PTHREAD_ONCE_INIT;
static void omagui_detach_jni(void *value)
{
    JavaVM *vm = value;
    if (vm) (*vm)->DetachCurrentThread(vm);
}
static void omagui_create_jni_key(void)
{
    pthread_key_create(&omagui_jni_thread_key, omagui_detach_jni);
}
static JNIEnv *omagui_jni(JavaVM *vm)
{
    JNIEnv *env = NULL;
    if ((*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6) == JNI_EDETACHED) {
        if ((*vm)->AttachCurrentThread(vm, &env, NULL) != JNI_OK) return NULL;
        pthread_once(&omagui_jni_thread_once, omagui_create_jni_key);
        pthread_setspecific(omagui_jni_thread_key, vm);
    }
    return env;
}

void __attribute__((weak)) omagui_android_set_activity(ANativeActivity *activity)
{
    pthread_mutex_lock(&omagui_activity_lock);
    omagui_activity = activity;
    pthread_mutex_unlock(&omagui_activity_lock);
    fb_hAndroidSetActivity(activity);
    if (activity) {
        fb_hAndroidSetKeyboardButtonVisible(0);
        fb_hAndroidSetKeyboardEnabled(1);
        /* This SDK also polls a padded EditText and synthesizes deletions.
           The modern Java InputConnection already forwards text explicitly.
           Release only the gfx driver's legacy IME reference; this adapter
           retains the real activity for density and focus-driven input.
           Window, rendering and native key/touch lifecycle remain installed. */
        fb_hAndroidSetActivity(NULL);
        omagui_reset_keys();
    }
}

int omagui_android_metrics(int *width, int *height, int *dpi,
                           int *left, int *top, int *usable_w, int *usable_h)
{
    ANativeWindow *window = fb_hAndroidAcquireWindow(NULL, NULL);
    if (!window) return 0;
    *width = ANativeWindow_getWidth(window);
    *height = ANativeWindow_getHeight(window);
    ANativeWindow_release(window);
    if (*width < 2 || *height < 2) return 0;
    *left = *top = 0; *usable_w = *width; *usable_h = *height;
    *dpi = 160;
    pthread_mutex_lock(&omagui_activity_lock);
    ANativeActivity *activity = omagui_activity;
    if (!activity) { pthread_mutex_unlock(&omagui_activity_lock); return 0; }
    AConfiguration *config = AConfiguration_new();
    if (config) {
        AConfiguration_fromAssetManager(config, activity->assetManager);
        int density = AConfiguration_getDensity(config);
        if (density >= 72 && density <= 1920) *dpi = density;
        AConfiguration_delete(config);
    }
    JNIEnv *env = omagui_jni(activity->vm);
    if (env && (*env)->PushLocalFrame(env, 24) == JNI_OK) {
        jclass activity_class = (*env)->GetObjectClass(env, activity->clazz);
        /* NativeActivity's original assetManager may retain its old density
           when Android replaces Resources during an in-place configuration
           change. The current Java Resources metrics track display overrides. */
        jmethodID get_resources = (*env)->GetMethodID(env, activity_class, "getResources", "()Landroid/content/res/Resources;");
        jobject resources = get_resources ? (*env)->CallObjectMethod(env, activity->clazz, get_resources) : NULL;
        jclass resources_class = resources ? (*env)->GetObjectClass(env, resources) : NULL;
        jmethodID get_metrics = resources_class ? (*env)->GetMethodID(env, resources_class, "getDisplayMetrics", "()Landroid/util/DisplayMetrics;") : NULL;
        jobject metrics = get_metrics ? (*env)->CallObjectMethod(env, resources, get_metrics) : NULL;
        jclass metrics_class = metrics ? (*env)->GetObjectClass(env, metrics) : NULL;
        jfieldID density_field = metrics_class ? (*env)->GetFieldID(env, metrics_class, "densityDpi", "I") : NULL;
        if (density_field && !(*env)->ExceptionCheck(env)) {
            int density = (*env)->GetIntField(env, metrics, density_field);
            if (density >= 72 && density <= 1920) *dpi = density;
        }
        if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
        jmethodID get_window = (*env)->GetMethodID(env, activity_class, "getWindow", "()Landroid/view/Window;");
        jobject java_window = get_window ? (*env)->CallObjectMethod(env, activity->clazz, get_window) : NULL;
        jclass window_class = java_window ? (*env)->GetObjectClass(env, java_window) : NULL;
        jmethodID get_decor = window_class ? (*env)->GetMethodID(env, window_class, "getDecorView", "()Landroid/view/View;") : NULL;
        jobject view = get_decor ? (*env)->CallObjectMethod(env, java_window, get_decor) : NULL;
        jclass view_class = view ? (*env)->GetObjectClass(env, view) : NULL;
        jclass rect_class = (*env)->FindClass(env, "android/graphics/Rect");
        jmethodID rect_ctor = rect_class ? (*env)->GetMethodID(env, rect_class, "<init>", "()V") : NULL;
        jobject rect = rect_ctor ? (*env)->NewObject(env, rect_class, rect_ctor) : NULL;
        jmethodID get_frame = view_class ? (*env)->GetMethodID(env, view_class, "getWindowVisibleDisplayFrame", "(Landroid/graphics/Rect;)V") : NULL;
        jmethodID get_location = view_class ? (*env)->GetMethodID(env, view_class, "getLocationOnScreen", "([I)V") : NULL;
        if (rect && get_frame && get_location && !(*env)->ExceptionCheck(env)) {
            jintArray location = (*env)->NewIntArray(env, 2);
            (*env)->CallVoidMethod(env, view, get_frame, rect);
            (*env)->CallVoidMethod(env, view, get_location, location);
            jint origin[2] = {0,0};
            (*env)->GetIntArrayRegion(env, location, 0, 2, origin);
            int l = (*env)->GetIntField(env, rect, (*env)->GetFieldID(env, rect_class, "left", "I")) - origin[0];
            int t = (*env)->GetIntField(env, rect, (*env)->GetFieldID(env, rect_class, "top", "I")) - origin[1];
            int r = (*env)->GetIntField(env, rect, (*env)->GetFieldID(env, rect_class, "right", "I")) - origin[0];
            int b = (*env)->GetIntField(env, rect, (*env)->GetFieldID(env, rect_class, "bottom", "I")) - origin[1];
            if (!(*env)->ExceptionCheck(env) && l >= 0 && t >= 0 && r <= *width && b <= *height && r > l && b > t) {
                *left = l; *top = t; *usable_w = r-l; *usable_h = b-t;
            }
        }
        if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
        (*env)->PopLocalFrame(env, NULL);
    }
    omagui_ime_visible = (*height - *usable_h - *top) > *height / 4;
    pthread_mutex_unlock(&omagui_activity_lock);
    return -1;
}

int omagui_android_keyboard_active(void) { return omagui_ime_visible; }
void omagui_android_keyboard(int visible)
{
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    double seconds = now.tv_sec + now.tv_nsec / 1e9;
    visible = !!visible;
    /* Focus and pointer paths may both request a keyboard in one frame. Allow
       opening/closing animation to settle before retrying the visibility request. */
    if ((visible == omagui_ime_visible && visible == omagui_ime_requested) ||
        (visible == omagui_ime_requested && seconds - omagui_ime_request_at < .5)) return;
    omagui_ime_requested = visible;
    omagui_ime_request_at = seconds;
    pthread_mutex_lock(&omagui_activity_lock);
    ANativeActivity *activity = omagui_activity;
    JNIEnv *env = NULL;
    if (activity) {
        env = omagui_jni(activity->vm);
        if (env) {
            jclass cls = (*env)->GetObjectClass(env, activity->clazz);
            jmethodID set_visible = (*env)->GetMethodID(env, cls, "setKeyboardVisibleFromNative", "(Z)V");
            if (set_visible) (*env)->CallVoidMethod(env, activity->clazz, set_visible, (jboolean)visible);
            if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
            (*env)->DeleteLocalRef(env, cls);
        }
        }
    pthread_mutex_unlock(&omagui_activity_lock);
}


/* Old gfxlib button events do not carry coordinates in their public union.
 * Capture Android's coordinates before that conversion, retaining short taps
 * and releases even when they both arrive between two rendered frames. */
#include <android/input.h>
extern void fb_hAndroidTouchEvent(const AInputEvent *);
static pthread_mutex_t omagui_pointer_lock=PTHREAD_MUTEX_INITIALIZER;
static int omagui_contacts[16][3],omagui_contact_count,omagui_touch_cancelled;
static int omagui_pointer_x,omagui_pointer_y,omagui_pointer_buttons;
static int omagui_pointer_edges[64][3],omagui_pointer_head,omagui_pointer_count;
void __attribute__((weak)) omagui_android_touch_event(const AInputEvent *event)
{
    int action=AMotionEvent_getAction(event)&AMOTION_EVENT_ACTION_MASK;
    int count=AMotionEvent_getPointerCount(event);
    if (count>0) {
        int x=(int)AMotionEvent_getX(event,0),y=(int)AMotionEvent_getY(event,0);
        pthread_mutex_lock(&omagui_pointer_lock);
        if (action==AMOTION_EVENT_ACTION_CANCEL) {
            omagui_touch_cancelled=1;
            omagui_pointer_head=0;omagui_pointer_count=0;
            x=-1;y=-1;
        }
        omagui_pointer_x=x;omagui_pointer_y=y;
        omagui_contact_count=0;
        int lifted=(AMotionEvent_getAction(event)&AMOTION_EVENT_ACTION_POINTER_INDEX_MASK)>>AMOTION_EVENT_ACTION_POINTER_INDEX_SHIFT;
        if (action!=AMOTION_EVENT_ACTION_UP && action!=AMOTION_EVENT_ACTION_CANCEL) {
            for (int i=0;i<count && omagui_contact_count<16;++i) {
                if (action==AMOTION_EVENT_ACTION_POINTER_UP && i==lifted) continue;
                int *contact=omagui_contacts[omagui_contact_count++];
                contact[0]=(int)AMotionEvent_getX(event,i);contact[1]=(int)AMotionEvent_getY(event,i);
                contact[2]=AMotionEvent_getPointerId(event,i);
            }
        }
        if (action==AMOTION_EVENT_ACTION_DOWN || action==AMOTION_EVENT_ACTION_UP || action==AMOTION_EVENT_ACTION_CANCEL) {
            omagui_pointer_buttons=(action==AMOTION_EVENT_ACTION_DOWN);
            if (omagui_pointer_count==64) { omagui_pointer_head=0;omagui_pointer_count=0;omagui_pointer_buttons=0; }
            int tail=(omagui_pointer_head+omagui_pointer_count)%64;
            omagui_pointer_edges[tail][0]=x;omagui_pointer_edges[tail][1]=y;
            omagui_pointer_edges[tail][2]=omagui_pointer_buttons;
            ++omagui_pointer_count;
        }
        pthread_mutex_unlock(&omagui_pointer_lock);
    }
    fb_hAndroidTouchEvent(event);
}
int omagui_android_pointer(int *x,int *y,int *buttons)
{
    int edge=0;
    pthread_mutex_lock(&omagui_pointer_lock);
    *x=omagui_pointer_x;*y=omagui_pointer_y;*buttons=omagui_pointer_buttons;
    if (omagui_pointer_count) {
        *x=omagui_pointer_edges[omagui_pointer_head][0];
        *y=omagui_pointer_edges[omagui_pointer_head][1];
        *buttons=omagui_pointer_edges[omagui_pointer_head][2];
        omagui_pointer_head=(omagui_pointer_head+1)%64;--omagui_pointer_count;edge=-1;
    }
    pthread_mutex_unlock(&omagui_pointer_lock);
    return edge;
}
int omagui_android_touch_count(void) {
    pthread_mutex_lock(&omagui_pointer_lock);
    int count=omagui_contact_count;
    pthread_mutex_unlock(&omagui_pointer_lock);
    return count;
}
int omagui_android_touch(int index,int *x,int *y,int *id) {
    int result=-1;
    pthread_mutex_lock(&omagui_pointer_lock);
    if (index>=0 && index<omagui_contact_count) {
        *x=omagui_contacts[index][0];*y=omagui_contacts[index][1];*id=omagui_contacts[index][2];result=0;
    }
    pthread_mutex_unlock(&omagui_pointer_lock);
    return result;
}



int omagui_android_take_touch_cancel(void) {
    pthread_mutex_lock(&omagui_pointer_lock);
    int cancelled=omagui_touch_cancelled;omagui_touch_cancelled=0;
    pthread_mutex_unlock(&omagui_pointer_lock);
    return cancelled;
}

/* The legacy SDK can leave its display-lock counter held after a native
 * surface transition. The GUI thread calls this only at its completed frame
 * boundary, outside any gfxlib drawing/ScreenLock scope. Its guarded unlock
 * releases a stale hold; update publishes the finished visible page. */
extern void fb_hAndroidUnlock(void);
extern void fb_hAndroidUpdate(void);
void omagui_android_present(void) {
    fb_hAndroidUnlock();
    fb_hAndroidUpdate();
}

/* IME commits can contain many characters in one UI-thread callback. The old
 * SDK's event ring is small: drain bounded batches on the editor thread so a
 * long filename/paste cannot overrun it. Key order includes releases/deletes. */
extern void fb_hAndroidKey(int32_t,int,int);
static pthread_mutex_t omagui_key_lock=PTHREAD_MUTEX_INITIALIZER;
static int omagui_keys[16384][3],omagui_key_head,omagui_key_count;
static void omagui_reset_keys(void) {
    pthread_mutex_lock(&omagui_key_lock);
    omagui_key_head=0;omagui_key_count=0;
    pthread_mutex_unlock(&omagui_key_lock);
}
JNIEXPORT jboolean JNICALL Java_org_freebasic_android_FreeBasicNativeActivity_omaguiQueueKey(
    JNIEnv *env,jclass cls,jint code,jint action,jint scalar)
{
    (void)env;(void)cls;
    if (code!=67 && scalar!='\t' && scalar!='\r' && scalar!='\n' &&
        (scalar<32 || scalar>=127)) return JNI_FALSE;
    pthread_mutex_lock(&omagui_key_lock);
    if (omagui_key_count==16384) { pthread_mutex_unlock(&omagui_key_lock);return JNI_FALSE; }
    int tail=(omagui_key_head+omagui_key_count)%16384;
    omagui_keys[tail][0]=code;omagui_keys[tail][1]=action;omagui_keys[tail][2]=scalar;
    ++omagui_key_count;
    pthread_mutex_unlock(&omagui_key_lock);
    return JNI_TRUE;
}
void omagui_android_poll_keys(void)
{
    for (int i=0;i<16;++i) {
        pthread_mutex_lock(&omagui_key_lock);
        if (!omagui_key_count) { pthread_mutex_unlock(&omagui_key_lock);break; }
        int code=omagui_keys[omagui_key_head][0],action=omagui_keys[omagui_key_head][1],scalar=omagui_keys[omagui_key_head][2];
        omagui_key_head=(omagui_key_head+1)%16384;--omagui_key_count;
        pthread_mutex_unlock(&omagui_key_lock);
        fb_hAndroidKey(code,action,scalar);
    }
}
