export interface NanouiBridge {
  call: <T = unknown>(method: string, ...args: unknown[]) => Promise<T>;
  on: <T = unknown>(event: string, callback: (payload: T) => void) => () => void;
  once: <T = unknown>(event: string, callback: (payload: T) => void) => () => void;
}

declare global {
  interface Window {
    nanoui?: NanouiBridge;
  }
}
