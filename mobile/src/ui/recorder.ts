/** The microphone of the telephone, as numbers. */
import { requestRecordingPermissionsAsync, setAudioModeAsync, useAudioStream } from 'expo-audio';

export interface Recorder { start: () => Promise<boolean>; stop: () => Promise<void> }
export function useRecorder(heard: (samples: Float32Array, rate: number) => void): Recorder {
  const { stream } = useAudioStream({ sampleRate: 16000, channels: 1, encoding: 'float32', onBuffer: ({ data, sampleRate, channels }) => {
    const all = new Float32Array(data);
    heard(channels > 1 ? all.filter((_, i) => i % channels === 0) : all, sampleRate);
  } });
  return {
    /** False: the person did not let it. */
    async start() {
      if (!(await requestRecordingPermissionsAsync()).granted) return false;
      await setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true });
      await stream.start();
      return true;
    },
    async stop() { stream.stop(); await setAudioModeAsync({ allowsRecording: false }); },
  };
}
