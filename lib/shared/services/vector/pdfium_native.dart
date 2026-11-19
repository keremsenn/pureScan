import 'dart:ffi';
import 'dart:io';

typedef Handle = Pointer<Void>;

final class FsRectF extends Struct {
  @Float()
  external double left;
  @Float()
  external double top;
  @Float()
  external double right;
  @Float()
  external double bottom;
}

final class FsMatrix extends Struct {
  @Float()
  external double a;
  @Float()
  external double b;
  @Float()
  external double c;
  @Float()
  external double d;
  @Float()
  external double e;
  @Float()
  external double f;
}

typedef WriteBlockNative =
    Int32 Function(
      Pointer<FpdfFileWrite> self,
      Pointer<Void> data,
      UnsignedLong size,
    );

final class FpdfFileWrite extends Struct {
  @Int32()
  external int version;
  external Pointer<NativeFunction<WriteBlockNative>> writeBlock;
}

class PdfObjType {
  static const text = 1;
  static const path = 2;
  static const image = 3;
  static const shading = 4;
  static const form = 5;
}

class BitmapFormat {
  static const gray = 1;
  static const bgr = 2;
  static const bgrx = 3;
  static const bgra = 4;
}

class PdfiumNative {
  PdfiumNative._(DynamicLibrary lib)
    : initLibrary = lib.lookupFunction<Void Function(), void Function()>(
        'FPDF_InitLibrary',
      ),
      getLastError = lib
          .lookupFunction<UnsignedLong Function(), int Function()>(
            'FPDF_GetLastError',
          ),
      loadMemDocument64 = lib
          .lookupFunction<
            Handle Function(Pointer<Void>, Size, Pointer<Char>),
            Handle Function(Pointer<Void>, int, Pointer<Char>)
          >('FPDF_LoadMemDocument64'),
      createNewDocument = lib
          .lookupFunction<Handle Function(), Handle Function()>(
            'FPDF_CreateNewDocument',
          ),
      closeDocument = lib
          .lookupFunction<Void Function(Handle), void Function(Handle)>(
            'FPDF_CloseDocument',
          ),
      getPageCount = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDF_GetPageCount',
          ),
      loadPage = lib
          .lookupFunction<
            Handle Function(Handle, Int32),
            Handle Function(Handle, int)
          >('FPDF_LoadPage'),
      closePage = lib
          .lookupFunction<Void Function(Handle), void Function(Handle)>(
            'FPDF_ClosePage',
          ),
      pageWidth = lib
          .lookupFunction<Float Function(Handle), double Function(Handle)>(
            'FPDF_GetPageWidthF',
          ),
      pageHeight = lib
          .lookupFunction<Float Function(Handle), double Function(Handle)>(
            'FPDF_GetPageHeightF',
          ),
      deviceToPage = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              Int32,
              Int32,
              Int32,
              Int32,
              Int32,
              Int32,
              Int32,
              Pointer<Double>,
              Pointer<Double>,
            ),
            int Function(
              Handle,
              int,
              int,
              int,
              int,
              int,
              int,
              int,
              Pointer<Double>,
              Pointer<Double>,
            )
          >('FPDF_DeviceToPage'),
      importPagesByIndex = lib
          .lookupFunction<
            Int32 Function(Handle, Handle, Pointer<Int32>, UnsignedLong, Int32),
            int Function(Handle, Handle, Pointer<Int32>, int, int)
          >('FPDF_ImportPagesByIndex'),
      saveAsCopy = lib
          .lookupFunction<
            Int32 Function(Handle, Pointer<FpdfFileWrite>, UnsignedLong),
            int Function(Handle, Pointer<FpdfFileWrite>, int)
          >('FPDF_SaveAsCopy'),
      flattenPage = lib
          .lookupFunction<
            Int32 Function(Handle, Int32),
            int Function(Handle, int)
          >('FPDFPage_Flatten'),
      getAnnotCount = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFPage_GetAnnotCount',
          ),
      removeAnnot = lib
          .lookupFunction<
            Int32 Function(Handle, Int32),
            int Function(Handle, int)
          >('FPDFPage_RemoveAnnot'),
      countObjects = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFPage_CountObjects',
          ),
      getObject = lib
          .lookupFunction<
            Handle Function(Handle, Int32),
            Handle Function(Handle, int)
          >('FPDFPage_GetObject'),
      removeObject = lib
          .lookupFunction<
            Int32 Function(Handle, Handle),
            int Function(Handle, Handle)
          >('FPDFPage_RemoveObject'),
      insertObject = lib
          .lookupFunction<
            Void Function(Handle, Handle),
            void Function(Handle, Handle)
          >('FPDFPage_InsertObject'),
      generateContent = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFPage_GenerateContent',
          ),
      destroyObject = lib
          .lookupFunction<Void Function(Handle), void Function(Handle)>(
            'FPDFPageObj_Destroy',
          ),
      objType = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFPageObj_GetType',
          ),
      objBounds = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Float>,
            ),
            int Function(
              Handle,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Float>,
            )
          >('FPDFPageObj_GetBounds'),
      objGetMatrix = lib
          .lookupFunction<
            Int32 Function(Handle, Pointer<FsMatrix>),
            int Function(Handle, Pointer<FsMatrix>)
          >('FPDFPageObj_GetMatrix'),
      objSetMatrix = lib
          .lookupFunction<
            Int32 Function(Handle, Pointer<FsMatrix>),
            int Function(Handle, Pointer<FsMatrix>)
          >('FPDFPageObj_SetMatrix'),
      objGetFillColor = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
            ),
            int Function(
              Handle,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
            )
          >('FPDFPageObj_GetFillColor'),
      objSetFillColor = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              UnsignedInt,
              UnsignedInt,
              UnsignedInt,
              UnsignedInt,
            ),
            int Function(Handle, int, int, int, int)
          >('FPDFPageObj_SetFillColor'),
      objGetStrokeColor = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
            ),
            int Function(
              Handle,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
              Pointer<UnsignedInt>,
            )
          >('FPDFPageObj_GetStrokeColor'),
      objSetStrokeColor = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              UnsignedInt,
              UnsignedInt,
              UnsignedInt,
              UnsignedInt,
            ),
            int Function(Handle, int, int, int, int)
          >('FPDFPageObj_SetStrokeColor'),
      createRect = lib
          .lookupFunction<
            Handle Function(Float, Float, Float, Float),
            Handle Function(double, double, double, double)
          >('FPDFPageObj_CreateNewRect'),
      pathSetDrawMode = lib
          .lookupFunction<
            Int32 Function(Handle, Int32, Int32),
            int Function(Handle, int, int)
          >('FPDFPath_SetDrawMode'),
      pathCountSegments = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFPath_CountSegments',
          ),
      formCountObjects = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFFormObj_CountObjects',
          ),
      formGetObject = lib
          .lookupFunction<
            Handle Function(Handle, UnsignedLong),
            Handle Function(Handle, int)
          >('FPDFFormObj_GetObject'),
      formRemoveObject = lib
          .lookupFunction<
            Int32 Function(Handle, Handle),
            int Function(Handle, Handle)
          >('FPDFFormObj_RemoveObject'),
      textGetFont = lib
          .lookupFunction<Handle Function(Handle), Handle Function(Handle)>(
            'FPDFTextObj_GetFont',
          ),
      textGetFontSize = lib
          .lookupFunction<
            Int32 Function(Handle, Pointer<Float>),
            int Function(Handle, Pointer<Float>)
          >('FPDFTextObj_GetFontSize'),
      textGetRenderMode = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFTextObj_GetTextRenderMode',
          ),
      textSetRenderMode = lib
          .lookupFunction<
            Int32 Function(Handle, Int32),
            int Function(Handle, int)
          >('FPDFTextObj_SetTextRenderMode'),
      createTextObj = lib
          .lookupFunction<
            Handle Function(Handle, Handle, Float),
            Handle Function(Handle, Handle, double)
          >('FPDFPageObj_CreateTextObj'),
      textSetText = lib
          .lookupFunction<
            Int32 Function(Handle, Pointer<Uint16>),
            int Function(Handle, Pointer<Uint16>)
          >('FPDFText_SetText'),
      imageGetBitmap = lib
          .lookupFunction<Handle Function(Handle), Handle Function(Handle)>(
            'FPDFImageObj_GetBitmap',
          ),
      imageSetBitmap = lib
          .lookupFunction<
            Int32 Function(Pointer<Handle>, Int32, Handle, Handle),
            int Function(Pointer<Handle>, int, Handle, Handle)
          >('FPDFImageObj_SetBitmap'),
      newImageObj = lib
          .lookupFunction<Handle Function(Handle), Handle Function(Handle)>(
            'FPDFPageObj_NewImageObj',
          ),
      newPage = lib
          .lookupFunction<
            Handle Function(Handle, Int32, Double, Double),
            Handle Function(Handle, int, double, double)
          >('FPDFPage_New'),
      bitmapCreateEx = lib
          .lookupFunction<
            Handle Function(Int32, Int32, Int32, Pointer<Void>, Int32),
            Handle Function(int, int, int, Pointer<Void>, int)
          >('FPDFBitmap_CreateEx'),
      bitmapDestroy = lib
          .lookupFunction<Void Function(Handle), void Function(Handle)>(
            'FPDFBitmap_Destroy',
          ),
      bitmapBuffer = lib
          .lookupFunction<
            Pointer<Uint8> Function(Handle),
            Pointer<Uint8> Function(Handle)
          >('FPDFBitmap_GetBuffer'),
      bitmapWidth = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFBitmap_GetWidth',
          ),
      bitmapHeight = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFBitmap_GetHeight',
          ),
      bitmapStride = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFBitmap_GetStride',
          ),
      bitmapFormat = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFBitmap_GetFormat',
          ),
      bitmapFillRect = lib
          .lookupFunction<
            Int32 Function(Handle, Int32, Int32, Int32, Int32, UnsignedLong),
            int Function(Handle, int, int, int, int, int)
          >('FPDFBitmap_FillRect'),
      renderPageBitmap = lib
          .lookupFunction<
            Void Function(
              Handle,
              Handle,
              Int32,
              Int32,
              Int32,
              Int32,
              Int32,
              Int32,
            ),
            void Function(Handle, Handle, int, int, int, int, int, int)
          >('FPDF_RenderPageBitmap'),
      textLoadPage = lib
          .lookupFunction<Handle Function(Handle), Handle Function(Handle)>(
            'FPDFText_LoadPage',
          ),
      textClosePage = lib
          .lookupFunction<Void Function(Handle), void Function(Handle)>(
            'FPDFText_ClosePage',
          ),
      textCountChars = lib
          .lookupFunction<Int32 Function(Handle), int Function(Handle)>(
            'FPDFText_CountChars',
          ),
      textGetUnicode = lib
          .lookupFunction<
            UnsignedInt Function(Handle, Int32),
            int Function(Handle, int)
          >('FPDFText_GetUnicode'),
      textGetLooseCharBox = lib
          .lookupFunction<
            Int32 Function(Handle, Int32, Pointer<FsRectF>),
            int Function(Handle, int, Pointer<FsRectF>)
          >('FPDFText_GetLooseCharBox'),
      textGetCharOrigin = lib
          .lookupFunction<
            Int32 Function(Handle, Int32, Pointer<Double>, Pointer<Double>),
            int Function(Handle, int, Pointer<Double>, Pointer<Double>)
          >('FPDFText_GetCharOrigin'),
      textGetTextObject = lib
          .lookupFunction<
            Handle Function(Handle, Int32),
            Handle Function(Handle, int)
          >('FPDFText_GetTextObject'),
      textGetBoundedText = lib
          .lookupFunction<
            Int32 Function(
              Handle,
              Double,
              Double,
              Double,
              Double,
              Pointer<Uint16>,
              Int32,
            ),
            int Function(
              Handle,
              double,
              double,
              double,
              double,
              Pointer<Uint16>,
              int,
            )
          >('FPDFText_GetBoundedText');

  static PdfiumNative? _instance;

  static PdfiumNative load({String? modulePath}) {
    if (_instance != null) return _instance!;
    final path =
        modulePath ??
        (Platform.isAndroid
            ? 'libpdfium.so'
            : Platform.isWindows
            ? 'pdfium.dll'
            : 'libpdfium.so');
    final native = PdfiumNative._(DynamicLibrary.open(path));
    native.initLibrary();
    return _instance = native;
  }

  final void Function() initLibrary;
  final int Function() getLastError;
  final Handle Function(Pointer<Void>, int, Pointer<Char>) loadMemDocument64;
  final Handle Function() createNewDocument;
  final void Function(Handle) closeDocument;
  final int Function(Handle) getPageCount;
  final Handle Function(Handle, int) loadPage;
  final void Function(Handle) closePage;
  final double Function(Handle) pageWidth;
  final double Function(Handle) pageHeight;
  final int Function(
    Handle,
    int,
    int,
    int,
    int,
    int,
    int,
    int,
    Pointer<Double>,
    Pointer<Double>,
  )
  deviceToPage;
  final int Function(Handle, Handle, Pointer<Int32>, int, int)
  importPagesByIndex;
  final int Function(Handle, Pointer<FpdfFileWrite>, int) saveAsCopy;
  final int Function(Handle, int) flattenPage;
  final int Function(Handle) getAnnotCount;
  final int Function(Handle, int) removeAnnot;
  final int Function(Handle) countObjects;
  final Handle Function(Handle, int) getObject;
  final int Function(Handle, Handle) removeObject;
  final void Function(Handle, Handle) insertObject;
  final int Function(Handle) generateContent;
  final void Function(Handle) destroyObject;
  final int Function(Handle) objType;
  final int Function(
    Handle,
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
  )
  objBounds;
  final int Function(Handle, Pointer<FsMatrix>) objGetMatrix;
  final int Function(Handle, Pointer<FsMatrix>) objSetMatrix;
  final int Function(
    Handle,
    Pointer<UnsignedInt>,
    Pointer<UnsignedInt>,
    Pointer<UnsignedInt>,
    Pointer<UnsignedInt>,
  )
  objGetFillColor;
  final int Function(Handle, int, int, int, int) objSetFillColor;
  final int Function(
    Handle,
    Pointer<UnsignedInt>,
    Pointer<UnsignedInt>,
    Pointer<UnsignedInt>,
    Pointer<UnsignedInt>,
  )
  objGetStrokeColor;
  final int Function(Handle, int, int, int, int) objSetStrokeColor;
  final Handle Function(double, double, double, double) createRect;
  final int Function(Handle, int, int) pathSetDrawMode;
  final int Function(Handle) pathCountSegments;
  final int Function(Handle) formCountObjects;
  final Handle Function(Handle, int) formGetObject;
  final int Function(Handle, Handle) formRemoveObject;
  final Handle Function(Handle) textGetFont;
  final int Function(Handle, Pointer<Float>) textGetFontSize;
  final int Function(Handle) textGetRenderMode;
  final int Function(Handle, int) textSetRenderMode;
  final Handle Function(Handle, Handle, double) createTextObj;
  final int Function(Handle, Pointer<Uint16>) textSetText;
  final Handle Function(Handle) imageGetBitmap;
  final int Function(Pointer<Handle>, int, Handle, Handle) imageSetBitmap;
  final Handle Function(Handle) newImageObj;
  final Handle Function(Handle, int, double, double) newPage;
  final Handle Function(int, int, int, Pointer<Void>, int) bitmapCreateEx;
  final void Function(Handle) bitmapDestroy;
  final Pointer<Uint8> Function(Handle) bitmapBuffer;
  final int Function(Handle) bitmapWidth;
  final int Function(Handle) bitmapHeight;
  final int Function(Handle) bitmapStride;
  final int Function(Handle) bitmapFormat;
  final int Function(Handle, int, int, int, int, int) bitmapFillRect;
  final void Function(Handle, Handle, int, int, int, int, int, int)
  renderPageBitmap;
  final Handle Function(Handle) textLoadPage;
  final void Function(Handle) textClosePage;
  final int Function(Handle) textCountChars;
  final int Function(Handle, int) textGetUnicode;
  final int Function(Handle, int, Pointer<FsRectF>) textGetLooseCharBox;
  final int Function(Handle, int, Pointer<Double>, Pointer<Double>)
  textGetCharOrigin;
  final Handle Function(Handle, int) textGetTextObject;
  final int Function(
    Handle,
    double,
    double,
    double,
    double,
    Pointer<Uint16>,
    int,
  )
  textGetBoundedText;
}
