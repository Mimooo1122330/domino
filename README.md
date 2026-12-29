<div dir="rtl" align="right">

# مساعد الدومينو — `DominoAssistant.dylib` (iOS ARM64)

مكتبة ديناميكية (`dylib`) لنظام `iOS` بمعمارية `ARM64` تعمل على الأجهزة غير المجلبريكة عبر حقنها داخل `IPA` (`Sideloadly` أو `LiveContainer` أو `SideStore`).

## مكونات المشروع

- `EngineJS.h`: محرك حسابات الدومينو المستخرج بشكل نظيف (خوارزمية `alpha-beta` + التوزيعات الموزونة `deal` / `every` / `weight` / `solve`).
- `DominoEngine.h` / `DominoEngine.m`: جسر `JavaScriptCore` (`JSContext`) مع دالة `computeBestMove(stateJson)` لتقييم أفضل نقلة وإرجاع النتيجة بصيغة `JSON`.
- `OverlayWindow.h` / `OverlayWindow.m`: نافذة `UIWindow` عائمة فوق التطبيق (`UIWindowLevelAlert + 100`) شفافة للمس في المساحات الفارغة، مع زر دائري قابل للسحب ولوحة عرض الاقتراحات.
- `ScreenScanner.h` / `ScreenScanner.m`: التقاط لقطة شاشة للنافذة الرئيسية باستخدام `drawViewHierarchyInRect:afterScreenUpdates:` كقاعدة جاهزة لربط `Vision` / `Template Matching` لاحقاً.
- `Tweak.m`: نقطة الدخول عبر `__attribute__((constructor))` لتهيئة الواجهة بعد إقلاع التطبيق بـ `2.5` ثانية.
- `Makefile` و `.github/workflows/build.yml`: بناء تلقائي على `macos-latest` وإخراج `DominoAssistant.dylib` موقّعاً مبدئياً في `Artifacts`.

</div>
