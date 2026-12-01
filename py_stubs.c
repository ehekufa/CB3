/*
 * Stub definitions for the CPython symbols referenced by the raylib CFFI
 * shared library (pypi wheel `raylib==6.2.0.0`). The game never calls into
 * Python; these symbols only need to exist so the dynamic linker can resolve
 * the .so at load time. Linked into the executable and exported via -rdynamic.
 */
void PyArg_UnpackTuple(void) {}
void PyBool_FromLong(void) {}
void PyErr_Occurred(void) {}
void PyEval_RestoreThread(void) {}
void PyEval_SaveThread(void) {}
double PyFloat_AsDouble(void) { return 0; }
void *PyFloat_FromDouble(double v) { (void)v; return 0; }
void *PyImport_ImportModule(const char *n) { (void)n; return 0; }
void *PyLong_FromLong(long v) { (void)v; return 0; }
void *PyLong_FromUnsignedLong(unsigned long v) { (void)v; return 0; }
void *PyLong_FromVoidPtr(void *p) { (void)p; return 0; }
void *PyObject_CallMethod(void *o, const char *n, const char *f, ...) { (void)o; (void)n; (void)f; return 0; }
void PyObject_Free(void *p) { (void)p; }
void *PyObject_Malloc(unsigned long s) { (void)s; return 0; }
void _Py_Dealloc(void *p) { (void)p; }
char _Py_NoneStruct[64];
