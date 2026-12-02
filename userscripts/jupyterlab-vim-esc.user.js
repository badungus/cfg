// ==UserScript==
// @name         JupyterLab Vim Mode Escape Conflict Resolver
// @namespace    http://tampermonkey.net/
// @version      0.2
// @description  Let Esc / Ctrl-[ reach jupyterlab-vim instead of being eaten by Vimium
// @match        http://localhost/*
// @match        http://127.0.0.1/*
// @run-at       document-start
// @grant        none
// ==/UserScript==

// Background (Vimium 2.4.2 source):
//  - Vimium listens for keydown/keyup on `window` in the capture phase, so it
//    sees every key before the page does.
//  - In insert mode (focus in an editable element, e.g. a CodeMirror cell),
//    Esc and Ctrl-[ make Vimium blur() the element and stopImmediatePropagation()
//    the keydown AND the keyup. CodeMirror never gets the key, the cell loses
//    focus, and you end up in JupyterLab command mode instead of vim normal mode.
//  - Vimium ignores untrusted (synthetic) events. Its listeners are wrapped in
//    forTrusted(). A re-dispatched copy of the key therefore reaches CodeMirror
//    without Vimium touching it.

(function () {
  'use strict';

  const isEscapeKey = (e) =>
    e.key === 'Escape' || (e.ctrlKey && !e.altKey && !e.metaKey && e.key === '[');

  // A JupyterLab CodeMirror 6 editor: notebook cells, file editor, console.
  const editorOf = (el) =>
    el && el.closest ? el.closest('.jp-CodeMirrorEditor .cm-content') : null;

  // Send an untrusted copy of the key to CodeMirror. Vimium ignores it, and
  // CodeMirror / codemirror-vim / JupyterLab key bindings all accept it.
  function sendEscape(target, src) {
    const init = {
      key: src ? src.key : 'Escape',
      code: src ? src.code : 'Escape',
      ctrlKey: src ? src.ctrlKey : false,
      shiftKey: src ? src.shiftKey : false,
      bubbles: true,
      cancelable: true,
      composed: true,
    };
    const keyCode = init.key === 'Escape' ? 27 : 219;
    for (const type of ['keydown', 'keyup']) {
      const ev = new KeyboardEvent(type, init);
      // Older code paths still read keyCode/which, which the constructor can't set.
      Object.defineProperty(ev, 'keyCode', { get: () => keyCode });
      Object.defineProperty(ev, 'which', { get: () => keyCode });
      target.dispatchEvent(ev);
    }
  }

  // Path 1: our window listener runs BEFORE Vimium's.
  // (Both are registered at document_start, so either one can win.)
  // Stop the real event so Vimium never sees it, then pass a synthetic copy on.
  const swallowedKeyups = new Set();
  window.addEventListener('keydown', (e) => {
    if (!e.isTrusted || !isEscapeKey(e)) return;
    const editor = editorOf(e.target);
    if (!editor) return;
    e.stopImmediatePropagation();
    e.preventDefault();
    swallowedKeyups.add(e.code);
    sendEscape(e.target, e);
  }, true);
  window.addEventListener('keyup', (e) => {
    if (e.isTrusted && swallowedKeyups.delete(e.code)) {
      e.stopImmediatePropagation(); // the synthetic keyup was already sent
    }
  }, true);

  // Path 2: Vimium ran first. It swallowed the key, so we never see it, but we
  // do see its blur(). A focus loss with no new focus target, while the window
  // is still focused and with no recent click, is Vimium's Esc. Undo it:
  // refocus the editor and pass the Escape on.
  let lastPointer = 0;
  window.addEventListener('pointerdown', () => { lastPointer = performance.now(); }, true);

  document.addEventListener('focusout', (e) => {
    const editor = editorOf(e.target);
    if (!editor || e.relatedTarget) return;            // focus moved somewhere real
    if (performance.now() - lastPointer < 500) return; // user clicked away
    setTimeout(() => {
      if (!document.hasFocus()) return;                // window/tab switch
      const active = document.activeElement;
      if (active && active !== document.body) return;  // something else took focus
      if (!editor.isConnected) return;
      editor.focus();
      sendEscape(editor, null);
    }, 0);
  }, true);
})();
