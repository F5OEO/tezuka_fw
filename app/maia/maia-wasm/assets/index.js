import init, { maia_wasm_start } from "./pkg/maia_wasm.js";

async function run() {
    await init();
    maia_wasm_start();
    attachStepControls();
    makeSettingsDraggable();
    attachResetPreferences();
}

// Clear browser-stored UI preferences and reload so WASM re-applies the
// hard-coded defaults from preferences.rs.
function attachResetPreferences() {
    const btn = document.getElementById("reset_preferences");
    if (!btn) return;
    btn.addEventListener("click", () => {
        if (!confirm("Reset all UI preferences to defaults and reload?")) return;
        try { localStorage.removeItem("preferences"); } catch (_) {}
        location.reload();
    });
}

// Mouse-wheel, Arrow-key, and custom +/- buttons for numeric inputs.
// Uses data-wheel-step (falls back to step attribute, then 1) so the
// increment preserves the input's decimal precision (e.g. 0.01 -> 0.015
// instead of 0.01 -> 1). Custom +/- buttons replace native spinners so
// touch users have a large, consistent tap target.
function attachStepControls() {
    const inputs = document.querySelectorAll(
        'form.ui input[type="number"], #settings input[type="number"]'
    );
    for (const input of inputs) {
        const rawStep = input.dataset.wheelStep ?? input.step;
        const step = rawStep && rawStep !== "any" ? parseFloat(rawStep) : 1;
        const decimals = decimalsOf(step);

        const bump = (dir) => {
            const current = parseFloat(input.value);
            const base = Number.isFinite(current) ? current : 0;
            input.value = (base + dir * step).toFixed(decimals);
            input.dispatchEvent(new Event("change", { bubbles: true }));
        };

        input.addEventListener("wheel", (e) => {
            if (document.activeElement !== input) return;
            e.preventDefault();
            bump(e.deltaY < 0 ? 1 : -1);
        }, { passive: false });

        input.addEventListener("keydown", (e) => {
            if (e.key === "ArrowUp") { e.preventDefault(); bump(1); }
            else if (e.key === "ArrowDown") { e.preventDefault(); bump(-1); }
        });

        wrapWithSpinners(input, bump);
    }
}

function wrapWithSpinners(input, bump) {
    const wrap = document.createElement("span");
    wrap.className = "num_field";

    const down = makeStepButton("step_down", "\u2212", "Decrement");
    const up   = makeStepButton("step_up",   "+",        "Increment");

    const parent = input.parentNode;
    parent.insertBefore(wrap, input);
    wrap.appendChild(down);
    wrap.appendChild(input);
    wrap.appendChild(up);

    down.addEventListener("click", (e) => { e.preventDefault(); bump(-1); });
    up.addEventListener  ("click", (e) => { e.preventDefault(); bump(1);  });
    addAutoRepeat(down, () => bump(-1));
    addAutoRepeat(up,   () => bump(1));
}

function makeStepButton(cls, glyph, label) {
    const b = document.createElement("button");
    b.type = "button";
    b.className = `step_btn ${cls}`;
    b.tabIndex = -1;
    b.textContent = glyph;
    b.setAttribute("aria-label", label);
    return b;
}

function addAutoRepeat(btn, fn) {
    let timer = null;
    let interval = null;
    const stop = () => {
        clearTimeout(timer);
        clearInterval(interval);
        timer = null;
        interval = null;
    };
    btn.addEventListener("pointerdown", (e) => {
        if (e.button !== undefined && e.button !== 0) return;
        timer = setTimeout(() => { interval = setInterval(fn, 80); }, 400);
    });
    btn.addEventListener("pointerup", stop);
    btn.addEventListener("pointerleave", stop);
    btn.addEventListener("pointercancel", stop);
}

function decimalsOf(n) {
    const s = n.toString();
    const i = s.indexOf(".");
    return i === -1 ? 0 : s.length - i - 1;
}

// Make the Settings dialog draggable by its header bar.
function makeSettingsDraggable() {
    const dialog = document.getElementById("settings");
    const handle = dialog?.querySelector(".dialog_header");
    if (!handle) return;

    let dragging = false;
    let offsetX = 0, offsetY = 0;

    handle.addEventListener("pointerdown", (e) => {
        if (e.button !== undefined && e.button !== 0) return;
        const rect = dialog.getBoundingClientRect();
        offsetX = e.clientX - rect.left;
        offsetY = e.clientY - rect.top;
        dragging = true;
        handle.setPointerCapture(e.pointerId);
        e.preventDefault();
    });

    handle.addEventListener("pointermove", (e) => {
        if (!dragging) return;
        const maxX = window.innerWidth - dialog.offsetWidth;
        const maxY = window.innerHeight - dialog.offsetHeight;
        const x = Math.max(0, Math.min(maxX, e.clientX - offsetX));
        const y = Math.max(0, Math.min(maxY, e.clientY - offsetY));
        dialog.style.position = "fixed";
        dialog.style.margin = "0";
        dialog.style.left = `${x}px`;
        dialog.style.top = `${y}px`;
    });

    handle.addEventListener("pointerup", (e) => {
        dragging = false;
        try { handle.releasePointerCapture(e.pointerId); } catch (_) {}
    });
}

run();
