@echo off
rem build-arm64.bat - configure and build one engine target on this Windows-on-ARM PC, the way v1.1.86-arm64
rem was built: Visual Studio's ARM64 environment first (vcvarsarm64.bat, which is what setup.py's vcvars_arch
rem now picks), then cmake from the venv that already carries cmake and ninja, with clang-cl named as C and
rem C++ compiler because ggml's arm64 CPU backend refuses MSVC.  Arguments after the target name are passed to
rem cmake --build, so `build-arm64.bat maya-ds4` builds that engine instead of the default.
rem
rem Nothing here is new: every flag is the one recorded in the v1.1.86-arm64 release's own build-engine.log,
rem with the paths pointing at this tree.

setlocal
set TREE=C:\Users\choop\Project-Maya ARM64 project folder\arm64-scratch\p1215
set VENV=C:\Users\choop\Project-Maya-ARM64-RTX-Spark-1.1.86-arm64\Project-Maya-ARM64-RTX-Spark-1.1.86-arm64\.venv
set CUDA=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.5
set CLANG=C:/Program Files/Microsoft Visual Studio/2022/Community/VC/Tools/Llvm/ARM64/bin/clang-cl.exe
set TARGET=%1
if "%TARGET%"=="" set TARGET=maya
rem (no extra-argument forwarding: in a batch file `shift` does not renumber %*, so collecting the tail here
rem  would hand cmake --build the target name a second time and it answers with its own usage text)

call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvarsarm64.bat" >nul 2>&1
if errorlevel 1 (echo vcvarsarm64.bat failed & exit /b 1)

"%VENV%\Scripts\cmake.exe" -G Ninja ^
  "-DCMAKE_MAKE_PROGRAM=%VENV%\Scripts\ninja.exe" ^
  -S "%TREE%" -B "%TREE%\build" ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DMAYA_ENABLE_CUDA=ON ^
  -DCMAKE_CUDA_ARCHITECTURES=121 ^
  -DMAYA_NATIVE_EXPERTS=ON ^
  -DMAYA_BUILD_TESTS=OFF ^
  "-DCMAKE_CUDA_COMPILER=%CUDA%\bin\nvcc.EXE" ^
  "-DCUDAToolkit_ROOT=%CUDA%" ^
  "-DMAYA_GGML_DIR=%TREE%\third_party\llama.cpp" ^
  "-DCMAKE_C_COMPILER=%CLANG%" ^
  "-DCMAKE_CXX_COMPILER=%CLANG%"
if errorlevel 1 (echo CONFIGURE FAILED & exit /b 2)

"%VENV%\Scripts\cmake.exe" --build "%TREE%\build" --target %TARGET% -j 7
if errorlevel 1 (echo BUILD FAILED: %TARGET% & exit /b 3)
echo BUILD OK: %TARGET%

