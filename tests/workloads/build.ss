;; Instrument a disposable copy of tracked sources. Keep local edits, and
;; never add the recorder, signing keys or fixture media to an app checkout.
(define (patch file from to)
  (let ([s (text file)]) (ensure (find-at s from) "Missing fixture anchor ~s in ~a" from file)
    (save file (replace s from to))))
(define (shorten-android-staging! gradle)
  (patch gradle "buildStagingDirectory new File(outputDir, 'cxx/platforms')"
         "buildStagingDirectory rootProject.file('../../c/' + metadata.id.tokenize('.').last() + '-' + providers.gradleProperty('moiRenderer').getOrElse('app'))"))
(define (instrument clone archive)
  (define main (path clone "platforms/shared/runtime/main.c"))
  (define java-dir (path clone "platforms/android/app/src/main/java/org/moi/scheme"))
  (if archive
      (unzip archive (parent clone))
      (let ([files (ok "git" "ls-files" "-z" "--" "platforms" "scheme" "tools" "registry" "assets"
                       "VERSION" "LICENSE" "UNICODE-LICENSE.txt" "moi" "moi.cmd")])
        (for-each (lambda (f) (copy (under root f) (under clone f))) (filter nonempty? (split files "\x0;")))))
  (copy "tests/workloads/trace.sls" (path clone "tools/production/moi/private/trace.sls"))
  (copy "tests/workloads/metrics.h" (path clone "platforms/shared/runtime/metrics.h"))
  (patch main "static int handled;"
         "static int handled;\n#include \"metrics.h\"")
  (patch main "BIND(moi_log);"
         "BIND(bench_section); BIND(bench_clock); BIND(bench_emit); BIND(bench_quit); BIND(bench_snapshot); BIND(bench_idle); BIND(bench_swipe); BIND(moi_log);")
  (patch main "SDL_AddEventWatch(lifecycle, NULL);"
         "bench_init = bench_clock(0); SDL_AddEventWatch(lifecycle, NULL);")
  (patch main "const char *choice = SDL_GetHint"
         "bench_window = bench_clock(0); const char *choice = SDL_GetHint")
  (patch main "moi_canvas_init(window, renderer);"
         "bench_renderer = bench_clock(0); moi_canvas_init(window, renderer);")
  (when phone?
    ;; CMake nests SDL_image's architecture probe below the already deep
    ;; throwaway SDK path. Keep Ninja within Windows path limits. One
    ;; private SDK per run, one ABI, and distinct fixture/renderer pairs.
    (when windows?
      (shorten-android-staging! (path clone "platforms/android/app/build.gradle")))
    (patch (path clone "platforms/android/host.cmake") "main PRIVATE log)"
           "main PRIVATE log android)")
    (patch (path clone "platforms/android/app/src/main/AndroidManifest.xml") "<activity android:name="
           "<profileable android:shell=\"true\"/>\n        <activity android:name="))
  (patch main "if (moi_events_wake(&e)) continue;"
         "if (bench_received(&e)) return 5;\n        if (moi_events_wake(&e)) continue;")
  (patch (path clone "platforms/shared/rendering/media.c") "media->total += pixels;"
         "media->total += pixels;\n    extern void bench_upload(int); bench_upload(media->total);")
  (patch main "moi_effects_end_frame(ok);" "bench_presented(ok); moi_effects_end_frame(ok);")
  (patch main "bool ok = SDL_RenderPresent(renderer);"
         "bench_readback();\n    bench_section(\"moi present\");\n    bool ok = SDL_RenderPresent(renderer);\n    bench_section(\"\");\n    if (ok && probe_dispatch && !probe_present) probe_present = SDL_GetPerformanceCounter();")
  (patch main "int main(int argc, char **argv) {"
         "int main(int argc, char **argv) {\n    bench_start = SDL_GetPerformanceCounter(); bench_enter();")
  (patch main "Sscheme_init(fatal_chez);"
         "bench_chez = bench_clock(0); Sscheme_init(fatal_chez);")
  (patch main "Sbuild_heap(NULL, register_api);"
         "Sbuild_heap(NULL, register_api); bench_heap = bench_clock(0);")
  (patch main "presented = true;"
         "presented = true; bench_frame = bench_clock(0); bench_ready();")
  (patch main "SDL_Log(\"moi: cannot show window: %s\", SDL_GetError());"
         "SDL_Log(\"moi: cannot show window: %s\", SDL_GetError());\n        else bench_shown();")
  (when (option 'sync-probe)
    (patch main "#include \"metrics.h\""
           "#define BENCH_SYNC\n#include \"metrics.h\"")
    (patch main "bool ok = SDL_RenderPresent(renderer);"
           "SDL_GPUDevice *device = SDL_GetGPURendererDevice(renderer);\n    Uint64 a = bench_clock(0);\n    if (!device || !SDL_FlushRenderer(renderer)) abort();\n    Uint64 b = bench_clock(0);\n    bool ok = SDL_RenderPresent(renderer);\n    Uint64 c = bench_clock(0);\n    if (!ok || !SDL_WaitForGPUIdle(device)) abort();\n    bench_flush = b - a;\n    bench_submit = c - b;\n    bench_wait = bench_clock(0) - c;")
    (patch (path clone "tools/production/moi/private/trace.sls") "(set! previous now)"
           "(note! (format \"SYNC ~a ~a ~a ~a\" phase (sample 9) (sample 10) (sample 11)))\n        (set! previous now)"))
  (when (option 'battery)
    (copy "tests/workloads/IdleSampler.java" (path java-dir "IdleSampler.java"))
    (patch (path java-dir "MoiActivity.java") "super.onCreate(state);"
           "super.onCreate(state); new IdleSampler(this);")
    (patch main "static void moi_wait(int ms) {"
           "#include <jni.h>\nstatic SDL_AtomicInt cap, waits;\nJNIEXPORT jint JNICALL Java_org_moi_scheme_IdleSampler_waitLimit(JNIEnv *env, jclass cls, jint limit) {\n    (void)env; (void)cls;\n    if (limit) {\n        SDL_SetAtomicInt(&cap, limit);\n        SDL_SetAtomicInt(&waits, 0);\n    }\n    return SDL_GetAtomicInt(&waits);\n}\nstatic void moi_wait(int ms) {\n    int limit = SDL_GetAtomicInt(&cap);\n    if (limit) ms = SDL_min(ms, limit);\n    SDL_AddAtomicInt(&waits, 1);")))
(define (prepare-app name clone proj results)
  (define example (path root "examples" name))
  (define src (path proj "main.ss"))
  (define fixture? (member name '("gallery" "video")))
  (define cfg (if fixture? (obj (cons "name" name))
                  (without (read-json (path example "moi.json")) "linkScheme")))
  (write-json (path proj "moi.json")
    (fold-left (lambda (o field) (with o (car field) (cdr field))) cfg
      (list (cons "id" (bench-id name)) '("version" . "0.1.0") '("versionCode" . 1) '("executable" . "Workload"))))
  (for-each (lambda (n)
    (let ([from (path example n)] [to (path proj n)])
      (cond [(dir? from) (copy-tree from to)] [(file? from) (copy from to)])))
    '("assets" "day" "folio" "sona" "tally" "icon.png" "icon.ico"))
  (copy (cat "tests/workloads/" name ".ss") src)
  (when (equal? name "gallery")
    (for-each (lambda (n) (copy "assets/moi.png" (path proj "assets" (format "~a.png" n)))) (iota 8)))
  (when (equal? name "video")
    (copy "tests/services/playback.mp4" (path proj "assets/playback.mp4"))
    (moi "add" "moi-playback" "--project" proj "--target" (if phone? abi "windows")))
  (when (option 'battery) (patch src "(m:with-effects s (m:after 'open .35))" "s"))
  (when (equal? name "tally")
    (let ([entry (path proj "tally/report.moi")])
      (save entry (cat "(library (tally report) (export report-new view update count-words)\n"
                       (text (path example "main.moi"))))
      (patch entry "(view/run (report-new) update view)" ")")))
  (when (equal? name "sona")
    (copy-tree (path example "tests/fixtures") (path proj "tests/fixtures"))
    (copy-tree (path example "tests/media") (path proj "assets"))
    (patch (path proj "sona/app.moi") "(export run-sona)"
           "(export run-sona update)")
    (patch (path proj "sona/app.moi") "(canvas/window-size! 1040 762)"
           "(canvas/window-size! 390 720)"))
  (for-each (lambda (renderer)
    (let* ([file (path results (cat name "-" renderer ".log"))]
           [argv (append (list scheme "--script" (path clone "tools/moi.ss") "build" proj "--target"
                               (if phone? abi "windows") "--release")
                         (if (equal? renderer "app") '() (list "--renderer" renderer)))])
      (ensure (zero? (execute argv file "" #t)) "Workload build failed. See ~a" file)
      (let ([artifact (built (replace (text file) "\r" ""))])
        (save (path results (cat name "-" renderer ".bytes")) (number->string (size artifact)))
        (if phone? (copy artifact (path proj (cat renderer ".apk"))) (unzip artifact (path proj renderer))))))
    (renderers name)))
