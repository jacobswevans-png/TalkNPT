const API_URL = "https://talknpt-backend.onrender.com/api/chat";
const promptBox = document.getElementById("prompt");
const statusBox = document.getElementById("status");
const answerBox = document.getElementById("answer");
let page = { title: "", url: "", text: "", selected: "" };

async function readPage() {
  const [tab] = await browser.tabs.query({ active: true, currentWindow: true });
  if (!tab) return;
  page.title = tab.title || "Current webpage";
  page.url = tab.url || "";
  try {
    const results = await browser.tabs.sendMessage(tab.id, { type: "TALKNPT_READ_PAGE" });
    page.text = (results && results.text) || "";
    page.selected = (results && results.selected) || "";
  } catch (_) {
    page.text = "";
  }
  document.getElementById("pageContext").textContent = page.title;
}
document.querySelectorAll("[data-mode]").forEach(button => button.addEventListener("click", () => {
  const mode = button.dataset.mode;
  if (mode === "summarise") promptBox.value = "Summarise this webpage. Include the key points and any important conclusions.";
  if (mode === "explain") promptBox.value = page.selected ? "Explain this selected text in simple terms:\n\n" + page.selected : "I haven't selected any text. Ask me to select text on the page and try again.";
  if (mode === "chat") promptBox.focus();
}));
async function send() {
  const question = promptBox.value.trim();
  if (!question) { statusBox.textContent = "Type a question first."; return; }
  statusBox.textContent = "TalkNPT is thinking…";
  answerBox.hidden = true;
  document.getElementById("send").disabled = true;
  try {
    const context = page.text ? page.text.slice(0, 14000) : "Page content unavailable.";
    const userMessage = "Current webpage: " + page.title + "\nURL: " + page.url + "\n\nPage content:\n" + context + "\n\nUser request: " + question;
    const response = await fetch(API_URL, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ messages: [{ role: "user", content: userMessage }] })
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(data.error || "Server error " + response.status);
    if (!data.reply) throw new Error("TalkNPT returned an empty response.");
    answerBox.textContent = data.reply;
    answerBox.hidden = false;
    statusBox.textContent = "Reply from TalkNPT";
  } catch (error) {
    statusBox.textContent = error.message || "Couldn't connect to TalkNPT.";
  } finally {
    document.getElementById("send").disabled = false;
  }
}
document.getElementById("send").addEventListener("click", send);
readPage();