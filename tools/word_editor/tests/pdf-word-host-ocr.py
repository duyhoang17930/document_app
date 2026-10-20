#!/usr/bin/env python3
"""Test-only Linux Tesseract C API adapter. Never used by the Android app.
Uses existing host libraries and the exact bundled eng/vie models; no downloads.
C API: tesseract/include/tesseract/capi.h (Apache-2.0).
"""
import ctypes as c
import ctypes.util
import sys

lib = c.CDLL(ctypes.util.find_library('tesseract'))
lept = c.CDLL(ctypes.util.find_library('lept'))
lib.TessBaseAPICreate.restype = c.c_void_p
lib.TessBaseAPIInit3.argtypes = [c.c_void_p, c.c_char_p, c.c_char_p]
lib.TessBaseAPIInit3.restype = c.c_int
lib.TessBaseAPISetPageSegMode.argtypes = [c.c_void_p, c.c_int]
lib.TessBaseAPISetImage2.argtypes = [c.c_void_p, c.c_void_p]
lib.TessBaseAPIGetHOCRText.argtypes = [c.c_void_p, c.c_int]
lib.TessBaseAPIGetHOCRText.restype = c.c_void_p
lib.TessDeleteText.argtypes = [c.c_void_p]
lib.TessBaseAPIDelete.argtypes = [c.c_void_p]
lept.pixRead.argtypes = [c.c_char_p]
lept.pixRead.restype = c.c_void_p
lept.pixDestroy.argtypes = [c.POINTER(c.c_void_p)]
api = lib.TessBaseAPICreate()
pix = c.c_void_p()
result = None
try:
    if lib.TessBaseAPIInit3(api, sys.argv[2].encode(), b'eng+vie'):
        raise RuntimeError('bundled-model-init-failed')
    pix = c.c_void_p(lept.pixRead(sys.argv[1].encode()))
    if not pix:
        raise RuntimeError('fixture-image-read-failed')
    lib.TessBaseAPISetPageSegMode(api, 3)
    lib.TessBaseAPISetImage2(api, pix)
    result = lib.TessBaseAPIGetHOCRText(api, 0)
    if not result:
        raise RuntimeError('recognition-failed')
    sys.stdout.write(c.string_at(result).decode('utf-8'))
finally:
    if result:
        lib.TessDeleteText(result)
    lib.TessBaseAPIDelete(api)
    if pix:
        lept.pixDestroy(c.byref(pix))
