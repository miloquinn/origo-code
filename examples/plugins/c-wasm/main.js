// Plugin driver: the toolchain and WASI shim are packaged assets, never CDN loads.
self.origoPlugin = {
  runners: {
    'community.c-wasm.c': {
      run: (context, api) => compile(context, api, true),
      build: (context, api) => compile(context, api, false)
    },
    'community.c-wasm.cpp': {
      run: (context, api) => compile(context, api, true),
      build: (context, api) => compile(context, api, false)
    }
  }
};
async function compile(context, api, execute) {
  const cpp = context.language === 'cpp';
  const title = cpp ? 'C++' : 'C';
  const standard = cpp ? 'gnu++20' : 'gnu17';
  globalThis.SharedArrayBuffer ??= class SharedArrayBuffer {};
  const packageRoot = 'vendor/packages/clang-wasm/';
  api.importScript(packageRoot + 'dist/clang-wasm-toolchain.global.js');
  const baseUrl = api.assetUrl(packageRoot + 'assets/runtime-manifest.v1.json').replace('runtime-manifest.v1.json', '');
  api.log('[System] 正在加载本地 ' + title + ' 工具链…');
  const toolchain = await self.clangWasmToolchain.createToolchain({ baseUrl, maxAssetBytes: 128 * 1024 * 1024 });
  try {
    return await toolchain.lock(async () => {
      api.log('[System] 正在编译 ' + title + ' 程序（Clang 22.1.8 / ' + standard + '）…');
      const pattern = cpp ? /^[A-Za-z0-9_.-]+\.(cpp|cc|cxx|hpp)$/ : /^[A-Za-z0-9_.-]+\.c$/;
      const fileName = pattern.test(context.fileName) ? context.fileName : cpp ? 'main.cpp' : 'main.c';
      const compiled = await toolchain.captureCompilerOutput(() => toolchain.runtime.compileArtifact(context.code, {
        language: cpp ? 'CPP' : 'C', fileName,
        compileArgs: [...self.clangWasmToolchain.CLANG_DRIVER_DEFAULT_ARGS, '-std=' + standard, '-Wall']
      }));
      const diagnostics = self.clangWasmToolchain.compilerDiagnostics(compiled.raw);
      diagnostics.forEach(line => api.log('[Compiler] ' + line));
      if (compiled.error) { api.log('[Error] ' + compiled.error.message); return { exitCode: 1 }; }
      const artifact = compiled.result;
      api.log('[System] ' + (cpp ? 'CPP_COMPILED_OK' : 'C_COMPILED_OK') + ' ' + artifact.bytes.byteLength + ' bytes');
      if (!execute) {
        api.emitArtifact(fileName.replace(/\.[^.]+$/, '.wasm'), artifact.bytes, 'application/wasm');
        return { exitCode: 0 };
      }
      api.log('[System] 正在运行已编译的 WebAssembly…');
      let inputSent = false;
      const result = await toolchain.execute(artifact, {
        args: context.args,
        stdin: () => {
          if (inputSent || !context.stdin) return null;
          inputSent = true;
          return context.stdin;
        },
        stdout: chunk => api.log(chunk),
        stderr: chunk => api.log('[Error] ' + chunk)
      });
      return { exitCode: result.exitCode };
    });
  } finally { toolchain.dispose(); }
}
