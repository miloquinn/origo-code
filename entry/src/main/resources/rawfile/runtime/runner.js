/* The page owns the deadline; a blocked worker can always be terminated. */
(() => {
  let active;
  const MAX_OUTPUT = 65536;
  const MAX_LINES = 2000;
  globalThis.origoRuntime = {
    start(request) {
      if (active && !active.done) return false;
      const worker = new Worker('worker.js');
      const state = { id: request.id, done: false, exitCode: 0, logs: [], bytes: 0, count: 0 };
      active = state;
      const append = (text) => {
        if (state.bytes >= MAX_OUTPUT || state.count >= MAX_LINES) return;
        const value = String(text).slice(0, MAX_OUTPUT - state.bytes);
        state.logs.push(value);
        state.bytes += value.length;
        state.count++;
      };
      const finish = (code, message) => {
        if (state.done) return;
        if (message) append(message);
        state.done = true;
        state.exitCode = code;
        clearTimeout(state.timer);
        worker.terminate();
      };
      state.stop = () => finish(130, '[System] 已停止运行。');
      state.timer = setTimeout(() => finish(124, '[Error] 执行超时，已停止本地运行。'), request.timeoutMs);
      worker.onmessage = ({ data }) => {
        if (state.done) return;
        if (!data || typeof data !== 'object') return;
        if (data.type === 'output') append(data.text);
        if (data.type === 'result') {
          try {
            const serialized = JSON.stringify(data.result);
            if (serialized.length > 32 * 1024 * 1024) throw new Error('插件返回结果过大');
            state.result = JSON.parse(serialized);
          } catch (_) { finish(1, '[Error] 插件返回结果无效或过大。'); }
        }
        if (data.type === 'done') finish(Number.isInteger(data.exitCode) ? data.exitCode : 1);
      };
      worker.onerror = (event) => finish(1, '[Error] ' + event.message);
      worker.postMessage(request);
      return true;
    },
    poll(id) {
      if (!active || active.id !== id) return null;
      return { done: active.done, exitCode: active.exitCode, logs: active.logs.splice(0),
        result: active.done ? active.result : undefined };
    },
    cancel(id) {
      if (!active || active.id !== id || active.done) return;
      active.stop();
    }
  };
})();
