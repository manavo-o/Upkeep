const tabList = document.querySelector(".demo-tabs");
const tabs = [...tabList.querySelectorAll("button")];
const panes = tabs.map((tab) => document.getElementById(tab.dataset.demo));

tabList.setAttribute("role", "tablist");
tabList.setAttribute("aria-label", "Explore Upkeep tools");

function selectDemo(index) {
  tabs.forEach((tab, tabIndex) => {
    const isSelected = index === tabIndex;
    const pane = panes[tabIndex];
    tab.setAttribute("aria-selected", String(isSelected));
    tab.tabIndex = isSelected ? 0 : -1;
    pane.hidden = !isSelected;
    pane.toggleAttribute("data-entering", isSelected);
  });
}

tabs.forEach((tab, index) => {
  tab.setAttribute("role", "tab");
  tab.setAttribute("aria-controls", panes[index].id);
  panes[index].setAttribute("role", "tabpanel");
  panes[index].setAttribute("aria-labelledby", tab.id);
  tab.addEventListener("click", () => selectDemo(index));
  tab.addEventListener("keydown", (event) => {
    const isVertical = tabList.getAttribute("aria-orientation") === "vertical";
    const nextKey = isVertical ? "ArrowDown" : "ArrowRight";
    const previousKey = isVertical ? "ArrowUp" : "ArrowLeft";
    let nextIndex;

    switch (event.key) {
      case nextKey:
        nextIndex = (index + 1) % tabs.length;
        break;
      case previousKey:
        nextIndex = (index + tabs.length - 1) % tabs.length;
        break;
      case "Home":
        nextIndex = 0;
        break;
      case "End":
        nextIndex = tabs.length - 1;
        break;
      default:
        return;
    }

    event.preventDefault();
    selectDemo(nextIndex);
    tabs[nextIndex].focus();
  });
});

const horizontalTabs = matchMedia("(max-width: 47rem)");
function updateOrientation() {
  tabList.setAttribute("aria-orientation", horizontalTabs.matches ? "horizontal" : "vertical");
}
horizontalTabs.addEventListener("change", updateOrientation);
updateOrientation();

selectDemo(0);
panes[0].removeAttribute("data-entering");
tabList.hidden = false;

const scanRows = document.querySelector(".scan-rows");
const scanStatus = document.getElementById("scan-status");
scanRows.disabled = false;
scanRows.addEventListener("change", () => {
  const selected = [...scanRows.querySelectorAll("input:checked")];
  const total = selected.reduce((sum, row) => sum + Number(row.dataset.size), 0);
  const size = total >= 1000 ? (total / 1000).toFixed(2) + " GB" : total + " MB";
  document.getElementById("selected-size").textContent = size;
  scanStatus.textContent = size + " selected for cleanup.";
});

const packageSearch = document.getElementById("package-search");
const packageRows = [...document.querySelectorAll("[data-package]")];
const packageResults = document.getElementById("package-results");
const packageEmpty = document.getElementById("package-empty");
const searchStatus = document.getElementById("search-status");

packageSearch.addEventListener("input", () => {
  const query = packageSearch.value.trim().toLowerCase();
  const matches = packageRows.filter((row) => {
    row.hidden = !row.dataset.package.includes(query);
    return !row.hidden;
  });
  packageResults.hidden = !matches.length;
  packageEmpty.hidden = Boolean(matches.length);
  searchStatus.textContent = matches.length + (matches.length === 1 ? " package found." : " packages found.");
});

const timerOptions = document.querySelector(".timer-options");
const timerButton = document.getElementById("timer-button");
const timerValue = document.getElementById("timer-value");
const timerLabel = document.getElementById("timer-label");
const timerStatus = document.getElementById("timer-status");
let timerEnd = 0;
let timerInterval;

function durationMinutes() {
  return Number(timerOptions.querySelector("input:checked").value);
}

function showTime(seconds) {
  const minutes = Math.floor(seconds / 60);
  const remainder = String(seconds % 60).padStart(2, "0");
  timerValue.textContent = minutes + ":" + remainder;
}

function stopTimer(label, status) {
  clearInterval(timerInterval);
  timerEnd = 0;
  timerOptions.disabled = false;
  timerButton.textContent = "Start demo";
  timerLabel.textContent = label;
  timerStatus.textContent = status;
}

timerOptions.addEventListener("change", () => {
  showTime(durationMinutes() * 60);
  timerLabel.textContent = "Ready to start";
});

timerButton.addEventListener("click", () => {
  if (timerEnd) {
    stopTimer("Ready to start", "Demo session stopped.");
    showTime(durationMinutes() * 60);
    return;
  }

  timerEnd = Date.now() + durationMinutes() * 60_000;
  timerOptions.disabled = true;
  timerButton.textContent = "Stop demo";
  timerLabel.textContent = "Demo session active";
  timerStatus.textContent = durationMinutes() + "-minute demo session started.";
  showTime(durationMinutes() * 60);
  timerInterval = setInterval(() => {
    const remaining = Math.max(0, Math.ceil((timerEnd - Date.now()) / 1000));
    showTime(remaining);
    if (!remaining) stopTimer("Session complete", "Demo session complete.");
  }, 250);
});
