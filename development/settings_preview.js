const $ = selector => document.querySelector(selector);
const values = {};
const requestedSection = new URLSearchParams(location.search).get("section");
let model, sectionId = requestedSection === "chat" ? "opt_sec_chat"
  : requestedSection === "notices" ? "opt_sec_notices" : "opt_sec_general";
let selectedAlert = "alertkind_level", loading = 0;
let bountyEvent = "posted", bountyDismissed = false;
const effects = ["tentacles", "swirl", "glow"];
const copy = {
  es: ["Vista previa", "Animación del aviso", "Tentáculos", "Remolino", "Solo brillo", "Ejemplo local con datos ficticios", "Cerrar", "Acción simulada"],
  en: ["Preview", "Notification effect", "Tentacles", "Swirl", "Glow only", "Local preview with sample data", "Close", "Simulated action"],
  fr: ["Aperçu", "Effet de notification", "Tentacules", "Tourbillon", "Lueur seulement", "Aperçu local avec des données fictives", "Fermer", "Action simulée"],
  pt: ["Prévia", "Efeito da notificação", "Tentáculos", "Redemoinho", "Só brilho", "Prévia local com dados fictícios", "Fechar", "Ação simulada"],
};
const bountyCopy = {
  es: { title: "Se Busca", minimap: "Aviso en el minimapa", widget: "Widget de pergamino", posted: "Nueva recompensa",
    claimed: "Recompensa cobrada", replay: "Probar aviso", open: "Ver orden", dismiss: "Cerrar aviso", disabled: "Avisos de Se Busca desactivados" },
  en: { title: "Bounties", minimap: "Minimap notification", widget: "Parchment widget", posted: "New bounty",
    claimed: "Bounty claimed", replay: "Play alert", open: "View warrant", dismiss: "Dismiss alert", disabled: "Bounty notifications are off" },
  fr: { title: "Primes", minimap: "Avis sur la minicarte", widget: "Avis sur parchemin", posted: "Nouvelle prime",
    claimed: "Prime réclamée", replay: "Tester l’avis", open: "Voir le mandat", dismiss: "Fermer l’avis", disabled: "Les avis de primes sont désactivés" },
  pt: { title: "Procurados", minimap: "Aviso no minimapa", widget: "Widget de pergaminho", posted: "Nova recompensa",
    claimed: "Recompensa resgatada", replay: "Testar aviso", open: "Ver mandado", dismiss: "Fechar aviso", disabled: "Avisos de recompensa desativados" },
};

function node(tag, className, text) {
  const el = document.createElement(tag);
  if (className) el.className = className;
  if (text !== undefined) el.textContent = text;
  return el;
}

function current(id) {
  const option = model.sections.flatMap(section => section.options).find(row => row.id === id);
  return values[id] ?? option?.value;
}

function selectedLabel(id) {
  const option = model.sections.flatMap(section => section.options).find(row => row.id === id);
  return option?.choices?.[current(id) - 1];
}

function select(items, value) {
  const control = node("select");
  items.forEach((item, i) => control.add(new Option(item, i + 1)));
  control.value = value;
  return control;
}

function action(option) {
  if (option.id === "opt_test_bounty") {
    sectionId = "opt_sec_notices";
    bountyEvent = "posted";
    bountyDismissed = false;
    render();
    return;
  }
  if (option.id === "opt_move") {
    showSample(option.id);
    return;
  }
  const descriptions = {
    opt_crew_guide: "Grunt’s Guide",
    opt_my_chars: "Ari · Main / Nox · Alt",
    opt_bug: "Blacktide · 1.3.0-rc2",
    opt_bindings: "LB / RB · A · B · D-pad",
  };
  $("#dialog-title").textContent = option.label;
  $("#dialog-body").textContent = descriptions[option.id] || copy[$("#language").value][7];
  $("dialog").showModal();
}

function optionRow(option) {
  if (option.featured) {
    const entry = node("button", "row featured");
    const arrow = node("span", null, "↗");
    arrow.setAttribute("aria-hidden", "true");
    entry.id = option.id;
    entry.append(node("span", null, option.label), arrow);
    entry.onclick = () => action(option);
    return entry;
  }
  const row = node("div", "row");
  const label = node(option.type === "action" ? "span" : "label", null, option.label);
  let control;
  if (option.type === "action") {
    control = node("button", null, option.id.startsWith("opt_test") ? model.labels.example : "↗");
    control.setAttribute("aria-label", option.label);
    control.onclick = () => action(option);
  } else if (option.type === "toggle") {
    control = node("input", "switch");
    control.type = "checkbox";
    control.checked = current(option.id);
    control.onchange = () => {
      values[option.id] = control.checked;
      if (option.id === "opt_bounty_alerts") bountyDismissed = false;
      showSample();
    };
  } else if (option.type === "select") {
    control = select(option.choices, current(option.id));
    control.onchange = () => {
      values[option.id] = Number(control.value);
      if (option.id === "opt_lang") {
        const languages = ["es", "en", "es", "fr", "pt"];
        $("#language").value = languages[Number(control.value) - 1];
        load();
      } else showSample();
    };
  } else {
    control = node("input");
    control.type = "range";
    Object.assign(control, { min: option.min, max: option.max, step: option.step, value: current(option.id) });
    const output = node("output", null, control.value + "%");
    const group = node("span", "value");
    group.append(control, output);
    control.oninput = () => {
      values[option.id] = Number(control.value);
      output.value = control.value + "%";
      showSample();
    };
    control.id = option.id;
    label.htmlFor = control.id;
    row.append(label, group);
    return row;
  }
  control.id = option.id;
  if (label.tagName === "LABEL") label.htmlFor = control.id;
  if (option.example) {
    const example = node("button", null, model.labels.example);
    example.onclick = () => { selectedAlert = option.id; showSample(); };
    const group = node("span", "value");
    group.append(example, control);
    row.append(label, group);
  } else row.append(label, control);
  return row;
}

function noticeRow() {
  const text = copy[$("#language").value];
  const row = node("div", "row notice-control");
  const label = node("label", null, text[1]);
  label.htmlFor = "notice-effect";
  const control = select(text.slice(2, 5), values.noticeEffect ?? 1);
  control.id = label.htmlFor;
  control.onchange = () => {
    values.noticeEffect = Number(control.value);
    showSample();
  };
  row.append(label, control);
  return row;
}

function emblem(size = 18) {
  const img = node("img", "emblem");
  img.src = "/alert-art/kraken";
  img.alt = "";
  img.width = img.height = size;
  return img;
}

function showBountySample(demo, replay) {
  const text = bountyCopy[$("#language").value];
  let container = demo.querySelector(".notice-sample");
  if (!container) {
    container = node("div", "notice-sample");
    container.append(node("div", "minimap-sample"), node("div", "notice-sample-tools"), node("div", "warrant-sample"));
    container.lastElementChild.style.width = "100%";
    demo.replaceChildren(container);
  }
  const [mini, tools, warrant] = container.children;
  const showMini = current("opt_bounty_notices") && current("opt_minimap");
  const showWidget = current("opt_bounty_alerts");
  const src = "/alerts?embed=" + (showMini ? effects[(values.noticeEffect ?? 1) - 1] : "idle");
  if (current("opt_minimap") && mini.firstElementChild?.getAttribute("src") !== src) {
    const preview = node("iframe");
    preview.src = src;
    preview.title = text.minimap;
    mini.replaceChildren(preview);
  } else if (!current("opt_minimap")) mini.replaceChildren();
  if (mini.firstElementChild) mini.firstElementChild.title = text.minimap;

  const event = select([text.posted, text.claimed], bountyEvent === "posted" ? 1 : 2);
  event.setAttribute("aria-label", copy[$("#language").value][0]);
  event.disabled = !showWidget;
  event.onchange = () => {
    bountyEvent = event.value === "1" ? "posted" : "claimed";
    bountyDismissed = false;
    showBountySample(demo, true);
  };
  const play = node("button", null, text.replay);
  play.disabled = !showWidget && !showMini;
  play.onclick = () => {
    bountyDismissed = false;
    if (showMini && mini.firstElementChild) mini.firstElementChild.src = src;
    showBountySample(demo, true);
  };
  tools.replaceChildren(event, play);
  if (!showWidget || bountyDismissed) {
    warrant.replaceChildren();
    if (!showWidget && !showMini) warrant.append(node("p", "demo-note", text.disabled));
    return;
  }
  const scroll = node("article", "bounty-scroll" + (replay ? " replaying" : ""));
  const dismiss = node("button", "dismiss", "×");
  dismiss.setAttribute("aria-label", text.dismiss);
  dismiss.onclick = () => { bountyDismissed = true; showBountySample(demo); };
  const open = node("button", null, text.open);
  open.onclick = () => {
    $("#dialog-title").textContent = text[bountyEvent];
    $("#dialog-body").textContent = "Nox Ashveil · Alterac · 30 g";
    $("dialog").showModal();
  };
  scroll.append(dismiss, node("p", "caption", text[bountyEvent]), node("h4", null, "Nox Ashveil"),
    node("p", "reward", "30 g"), open);
  warrant.replaceChildren(scroll);
}

function showSample(actionId) {
  const box = $("#sample"), demo = $("#demo");
  const group = sectionId.replace("opt_sec_", "");
  box.hidden = false;
  if (group === "notices") {
    showBountySample(demo);
    return;
  }
  if (group === "map") {
    const map = node("div", "example");
    map.style.background = "radial-gradient(ellipse at 70% 35%, #504633, #263728 60%, #1a221d)";
    map.style.minHeight = "108px";
    if (current("opt_minimap")) map.append(emblem(23));
    if (current("opt_guild_map")) map.append(document.createTextNode("  "), current("opt_gmap_style") === 2 ? "●  ●" : emblem(17));
    if (current("opt_guild_map") && current("opt_guild_minimap")) {
      const mini = node("div", "demo-note", current("opt_gmap_style") === 2 ? "◉ •" : "◉");
      if (current("opt_gmap_style") === 1) mini.append(emblem(12));
      map.append(mini);
    }
    demo.replaceChildren(map);
    return;
  }
  const example = node("div", "example");
  if (group === "general") {
    example.append(node("h3", null, "Blacktide"));
    example.style.background = "rgb(47 37 49 / " + current("opt_bg_opacity") / 100 + ")";
    if (actionId === "opt_move") {
      example.draggable = true;
      let offset;
      example.ondragstart = e => { offset = e.clientY; e.dataTransfer.setData("text/plain", "Blacktide"); };
      example.ondragend = e => { example.style.transform = "translateY(" + Math.max(-35, Math.min(35, e.clientY - offset)) + "px)"; };
    }
    if (current("opt_gamepad") !== 3) example.append(node("p", "demo-note", "LB   ·   A   ·   B   ·   RB"));
  } else if (group === "alerts" || group === "alertdisp") {
    const option = model.sections.flatMap(s => s.options).find(row => row.id === selectedAlert);
    example.append(node("h3", null, option.label), node("p", "demo-note", "Ari · Blacktide"));
    example.style.width = current("opt_alert_width") / 2 + "%";
    example.style.minHeight = current("opt_alert_height") * 0.58 + "px";
    example.style.opacity = current("opt_alerts") && (group === "alertdisp" || current(selectedAlert)) ? "1" : "0.35";
    demo.style.alignItems = ["start", "center", "end"][current("opt_alert_pos") - 1] || "center";
    if (group === "alertdisp") example.append(node("p", "demo-note", selectedLabel("opt_alert_duration")));
  } else if (group === "chat") {
    if (current("opt_emblem_chat")) example.append(emblem(10 + current("opt_emblem_size") * 4), " ");
    example.append("Ari: ¡La marea sube!");
    if (current("opt_emblem_bubbles")) {
      const bubble = node("p", "demo-note");
      bubble.append(emblem(10 + current("opt_emblem_bubble_size") * 4), " Blacktide");
      example.append(bubble);
    }
    if (current("opt_wm_panel")) example.append(node("p", "demo-note", "Whisper Messenger" + (current("opt_wm_notify") ? " • 1" : "")));
    if (!current("opt_community_chat")) example.style.opacity = "0.55";
  } else if (group === "plates") {
    if (current("opt_plate_tags")) example.append(emblem(), " " + (current("opt_plate_guilds") === 3 ? "Blacktide" : "The Tide Rises"));
    example.append(node("h3", null, "Ari"));
    const hp = node("progress");
    hp.max = 100;
    hp.value = 85;
    hp.style.width = "100%";
    example.append(hp);
  } else if (group === "bounty") {
    const section = model.sections.find(item => item.id === sectionId);
    example.append(node("h3", null, section.label), "Nox · 30 g");
    example.style.opacity = current("opt_bounty_alerts") || actionId ? "1" : "0.4";
    if (current("opt_bounty_warn")) example.append(node("p", "demo-note", "⚑ Nox"));
  }
  demo.replaceChildren(example);
}

function render() {
  const text = copy[$("#language").value];
  $("#title").textContent = model.labels.title;
  $("#sample-title").textContent = text[0];
  $("#footer").textContent = text[5];
  $("#dialog-close").textContent = text[6];
  $("nav").replaceChildren(...model.sections.map(section => {
    const button = node("button", null, section.label);
    const edge = node("span", "edge");
    edge.setAttribute("aria-hidden", "true");
    button.append(edge);
    button.setAttribute("aria-current", section.id === sectionId);
    button.onclick = () => {
      sectionId = section.id;
      render();
      $("nav button[aria-current=true]").focus();
    };
    return button;
  }));
  const active = model.sections.find(section => section.id === sectionId);
  $("#section-title").textContent = active.label;
  const language = $("#language").value;
  const title = { es: "Estado del chat", en: "Chat status", fr: "État du clavardage", pt: "Status do chat" }[language];
  $("#connection-title").textContent = title;
  const iframe = $("#connection iframe");
  iframe.title = title;
  const scenario = new URLSearchParams(location.search).get("scenario");
  const params = new URLSearchParams({ view: "settings", lang: language });
  if (["online", "grace", "offline", "waiting"].includes(scenario)) params.set("scenario", scenario);
  const src = "/?" + params;
  if (iframe.getAttribute("src") !== src) iframe.src = src;
  const rows = active.options.filter(option => option.id !== "opt_bounty_alerts").map(optionRow);
  if (sectionId === "opt_sec_notices") {
    const text = bountyCopy[language];
    const notice = active.options.find(option => option.id === "opt_bounty_notices");
    const widget = model.sections.flatMap(section => section.options).find(option => option.id === "opt_bounty_alerts");
    const heading = node("h3", "bounty-widget-controls", text.title);
    rows.splice(0, 1, noticeRow(), heading,
      optionRow({ ...notice, label: text.minimap }), optionRow({ ...widget, label: text.widget }));
  }
  $("#rows").replaceChildren(...rows);
  $("#demo").style.alignItems = "";
  showSample();
}

async function load() {
  const request = ++loading;
  const language = $("#language").value;
  document.documentElement.lang = language === "es" ? "es-AR" : language;
  try {
    const response = await fetch("/settings-data?lang=" + language);
    if (!response.ok) throw Error(await response.text());
    const result = await response.json();
    if (request !== loading) return;
    model = result;
    $("#error").textContent = "";
    render();
  } catch (err) {
    if (request === loading) $("#error").textContent = err.message;
  }
}

$("#skin").onchange = e => { $(".window").dataset.skin = e.target.value; };
$("#language").onchange = load;
$("nav").addEventListener("keydown", event => {
  const links = [...$("nav").children];
  const index = links.indexOf(event.target);
  if (event.key === "ArrowDown" || event.key === "ArrowUp") {
    event.preventDefault();
    const next = links[index + (event.key === "ArrowDown" ? 1 : -1)];
    if (next) next.click();
  } else if (event.key === "ArrowRight") {
    event.preventDefault();
    $("#rows").querySelector("select, input, button")?.focus();
  }
});
$("#rows").addEventListener("keydown", event => {
  if (event.key === "Escape") $("nav button[aria-current=true]")?.focus();
});
load();
