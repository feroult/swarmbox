/** The microphone of a browser, for the app as the tests run it. */
import { useRef } from 'react';
import type { Recorder } from './recorder';

export function useRecorder(heard: (samples: Float32Array, rate: number) => void): Recorder {
  const on = useRef<{ stop: () => void } | null>(null);
  return {
    async start() {
      let media: MediaStream;
      try { media = await navigator.mediaDevices.getUserMedia({ audio: true }); } catch { return false; }
      const audio = new AudioContext();
      const node = audio.createScriptProcessor(4096, 1, 1);
      node.onaudioprocess = (e) => heard(new Float32Array(e.inputBuffer.getChannelData(0)), audio.sampleRate);
      audio.createMediaStreamSource(media).connect(node);
      node.connect(audio.destination);
      on.current = { stop: () => { node.disconnect(); for (const t of media.getTracks()) t.stop(); audio.close(); } };
      return true;
    },
    async stop() { on.current?.stop(); on.current = null; },
  };
}
