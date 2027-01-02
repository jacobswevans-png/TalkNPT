browser.runtime.onMessage.addListener(message => {
  if (message && message.type === "TALKNPT_READ_PAGE") {
    const selected = window.getSelection ? String(window.getSelection()).trim() : "";
    const text = document.body ? (document.body.innerText || "").slice(0, 18000) : "";
    return Promise.resolve({ title: document.title, url: location.href, selected, text });
  }
  return undefined;
});