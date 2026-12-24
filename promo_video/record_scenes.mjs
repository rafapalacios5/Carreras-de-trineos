/**
 * Director de grabación automatizado con Microsoft Playwright (1920x1080, 16:9).
 *
 * Graba escenas reales del simulador 3D (`web_3d_simulator/`) sin modificar
 * el juego ni inventar mecánicas, y genera `raw_recordings/manifest.json`
 * con los timestamps exactos de cada momento clave para la edición del tráiler.
 */

import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { chromium } from 'playwright';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const RAW_DIR = path.join(__dirname, 'raw_recordings');
const BASE_URL = process.env.GAME_URL || 'http://localhost:8090/web_3d_simulator/';
const VIEWPORT = { width: 1920, height: 1080 };

fs.rmSync(RAW_DIR, { recursive: true, force: true });
fs.mkdirSync(RAW_DIR, { recursive: true });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Movimiento suave y natural del ratón hacia un elemento o coordenada. */
async function smoothMove(page, x, y, steps = 22) {
  await page.mouse.move(x, y, { steps });
}

async function smoothClick(page, locator) {
  const box = await locator.boundingBox();
  if (!box) throw new Error('Elemento no visible para clic');
  await smoothMove(page, box.x + box.width / 2, box.y + box.height / 2, 18);
  await sleep(120);
  await page.mouse.down();
  await sleep(60);
  await page.mouse.up();
}

/** Arrastra suavemente el visor 3D del personaje para rotarlo 360°. */
async function smoothDragPreview(page, durationMs = 1700) {
  const box = await page.locator('#pilot-preview-stage').boundingBox();
  if (!box) return;
  const startX = box.x + box.width * 0.25;
  const endX = box.x + box.width * 0.80;
  const y = box.y + box.height * 0.52;
  await smoothMove(page, startX, y, 12);
  await page.mouse.down();
  const steps = Math.max(16, Math.round(durationMs / 35));
  await page.mouse.move(endX, y, { steps });
  await page.mouse.up();
}

/** Crea un contexto Playwright con grabación 1920x1080 y espera a que los 6 .glb carguen. */
async function openRecordedPage(browser, label) {
  const context = await browser.newContext({
    viewport: VIEWPORT,
    recordVideo: {
      dir: RAW_DIR,
      size: VIEWPORT,
    },
  });
  const page = await context.newPage();
  const consoleErrors = [];
  page.on('console', (msg) => {
    if (msg.type() === 'error') consoleErrors.push(msg.text());
  });
  page.on('pageerror', (err) => consoleErrors.push(String(err)));

  const recordingStartMs = Date.now();
  await page.goto(BASE_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });

  // Esperar a que los 6 modelos 3D (.glb) terminen de cargar y desaparezca el banner
  await page.waitForFunction(() => {
    const b = document.getElementById('loading-banner');
    return b && getComputedStyle(b).display === 'none';
  }, { timeout: 45000 });

  // Ocultar el panel lateral derecho usando su botón "Guardar ✕" para imagen 16:9 completa
  await page.locator('#btn-hide-sidebar-inside').click();
  await sleep(450);

  const readySec = (Date.now() - recordingStartMs) / 1000;
  console.log(`[${label}] Listo en t=${readySec.toFixed(2)}s (errores consola: ${consoleErrors.length})`);

  const elapsedSec = () => (Date.now() - recordingStartMs) / 1000;

  async function finishAndSave(targetFilename) {
    const video = page.video();
    await context.close();
    const rawPath = await video.path();
    const finalPath = path.join(RAW_DIR, targetFilename);
    fs.renameSync(rawPath, finalPath);
    console.log(`[${label}] Guardado -> ${targetFilename} (errores: ${consoleErrors.length})`);
    return finalPath;
  }

  return { context, page, elapsedSec, readySec, finishAndSave, consoleErrors };
}

async function main() {
  console.log('🎬 Iniciando grabación cinematográfica con Playwright (1920x1080)...');

  // Lanzar Chromium con aceleración WebGL (Metal/ANGLE en macOS) para fluidez 3D
  const browser = await chromium.launch({
    headless: false,
    args: [
      '--use-gl=angle',
      '--use-angle=metal',
      '--enable-webgl',
      '--ignore-gpu-blocklist',
      '--window-size=1920,1080',
    ],
  });

  const manifest = {
    recordedAt: new Date().toISOString(),
    resolution: '1920x1080',
    scenes: {},
  };

  try {
    // =========================================================================
    // ESCENA 1: INTRODUCCIÓN + ESCENA 2: SELECCIÓN DE LOS 6 PERSONAJES
    // =========================================================================
    {
      const rec = await openRecordedPage(browser, 'Escenas 1 y 2 (Intro + 6 Pilotos)');
      const { page, elapsedSec } = rec;

      const introStart = elapsedSec();
      // Toma limpia del menú inicial y giro suave del trineo de Mateo Blitz
      await smoothDragPreview(page, 2400);
      await sleep(3600);
      const introEnd = elapsedSec();

      // Recorrer los 6 competidores reales dando protagonismo a cada modelo 3D
      const racerCards = page.locator('#menu-racer-cards .racer-card');
      const racerCount = await racerCards.count();
      const charClips = [];

      for (let i = 0; i < racerCount; i++) {
        await smoothClick(page, racerCards.nth(i));
        await sleep(220);
        const name = (await page.locator('#preview-pilot-name').textContent())?.trim() || `Piloto ${i + 1}`;
        const gear = (await page.locator('#preview-pilot-gear').textContent())?.trim() || '';
        const t0 = elapsedSec();
        await smoothDragPreview(page, 1800);
        await sleep(850);
        const t1 = elapsedSec();
        charClips.push({ index: i, name, gear, start: t0, end: t1 });
        console.log(`  👤 Personaje ${i + 1}/6: ${name} (${t0.toFixed(1)}s - ${t1.toFixed(1)}s)`);
      }

      const file = await rec.finishAndSave('take1_intro_and_chars.webm');
      manifest.scenes.intro = { file, start: introStart, end: introEnd };
      manifest.scenes.characters = { file, clips: charClips };
    }

    // =========================================================================
    // ESCENA 3: LOS 5 CIRCUITOS (Paisajes, formas, rampas, obstáculos, panorámicas)
    // =========================================================================
    {
      const rec = await openRecordedPage(browser, 'Escena 3 (5 Circuitos)');
      const { page, elapsedSec } = rec;

      const trackCards = page.locator('#menu-track-cards .track-card');
      const trackCount = await trackCards.count();
      const trackClips = [];

      // Elegimos distintos pilotos para dar variedad visual en cada circuito
      const pilotIndices = [0, 1, 4, 3, 5];

      for (let i = 0; i < trackCount; i++) {
        // Asegurar menú abierto
        const menuVisible = await page.locator('#start-menu').isVisible();
        if (!menuVisible) {
          await page.locator('#btn-open-menu').click();
          await sleep(350);
        }

        await page.locator('#menu-racer-cards .racer-card').nth(pilotIndices[i % pilotIndices.length]).click();
        await sleep(150);
        await smoothClick(page, trackCards.nth(i));
        const trackTitle = (await trackCards.nth(i).locator('.track-name span').first().textContent())?.trim() || `Circuito ${i + 1}`;
        await sleep(300);

        // Iniciar carrera
        await page.locator('#btn-start-race').click();
        // Esperar a que termine el conteo 3-2-1-YA (aprox 2.7s)
        await page.waitForFunction(() => {
          const ov = document.getElementById('countdown-overlay');
          return ov && getComputedStyle(ov).display === 'none';
        }, { timeout: 10000 });

        // Activar piloto automático para una conducción fluida y cinematográfica
        const autoBtn = page.locator('#btn-autopilot');
        const autoTxt = await autoBtn.textContent();
        if (autoTxt && autoTxt.includes('OFF')) {
          await autoBtn.click();
        }
        await sleep(600);

        // 1) Toma persecución dinámica (2.6s)
        const chaseStart = elapsedSec();
        await sleep(2700);
        const chaseEnd = elapsedSec();

        // 2) Cambiar a cámara Aérea/Panorámica para destacar forma y paisaje navideño
        // Persecución -> Órbita 3D -> Aérea (2 clics)
        await page.locator('#btn-cam').click();
        await sleep(350);
        const orbitStart = elapsedSec();
        await sleep(1600);
        const orbitEnd = elapsedSec();

        await page.locator('#btn-cam').click();
        await sleep(350);
        const aerialStart = elapsedSec();
        await sleep(1600);
        const aerialEnd = elapsedSec();

        // Regresar cámara a Persecución para el siguiente circuito
        await page.locator('#btn-cam').click();
        await sleep(200);

        trackClips.push({
          index: i,
          name: trackTitle,
          chase: { start: chaseStart, end: chaseEnd },
          orbit: { start: orbitStart, end: orbitEnd },
          aerial: { start: aerialStart, end: aerialEnd },
        });
        console.log(`  🏔️ Circuito ${i + 1}/5 grabado: ${trackTitle}`);
      }

      const file = await rec.finishAndSave('take2_circuits.webm');
      manifest.scenes.circuits = { file, clips: trackClips };
    }

    // =========================================================================
    // ESCENA 4: PODERES ESPECIALES (Recoger y activar los 5 poderes reales)
    // =========================================================================
    {
      const rec = await openRecordedPage(browser, 'Escena 4 (5 Poderes Especiales)');
      const { page, elapsedSec } = rec;

      const wantedPowers = [
        'Turbo Cohete',
        'Bola Teledirigida',
        'Trampa Helada',
        'Estrella Arcoíris',
        'Rayo Congelante',
      ];
      const capturedPowers = {};

      // Iniciar en Glaciar Alpino (rectas limpias con filas de bloques ? muy visibles)
      await page.locator('#menu-racer-cards .racer-card').nth(2).click(); // Sofía Frost
      await page.locator('#menu-track-cards .track-card').nth(0).click(); // Glaciar Alpino
      await sleep(200);
      await page.locator('#btn-start-race').click();
      await page.waitForFunction(() => {
        const ov = document.getElementById('countdown-overlay');
        return ov && getComputedStyle(ov).display === 'none';
      }, { timeout: 10000 });

      // Conducir en modo manual manteniendo aceleración + alineación con los cubos ?
      // (Los cubos ? están en lanes -3.3, -1.1, +1.1, +3.3; lane ~1.1 siempre choca un cubo!)
      await page.keyboard.down('ArrowUp');
      const maxSearchStart = Date.now();
      let nudgeToggle = false;

      while (Object.keys(capturedPowers).length < wantedPowers.length && (Date.now() - maxSearchStart) < 115000) {
        // Si terminó la carrera de 3 vueltas antes de conseguir los 5, hacer revancha rápida
        const finishVisible = await page.locator('#finish-modal').isVisible();
        if (finishVisible) {
          await page.keyboard.up('ArrowUp');
          await page.locator('#btn-finish-rematch').click();
          await page.waitForFunction(() => {
            const ov = document.getElementById('countdown-overlay');
            return ov && getComputedStyle(ov).display === 'none';
          }, { timeout: 10000 });
          await page.keyboard.down('ArrowUp');
          continue;
        }

        // Pequeña corrección lateral para pasar justo por la línea de cubos ? (lane ~ +1.1 / -1.1)
        nudgeToggle = !nudgeToggle;
        const steerKey = nudgeToggle ? 'ArrowRight' : 'ArrowLeft';
        await page.keyboard.down(steerKey);
        await sleep(160);
        await page.keyboard.up(steerKey);
        await sleep(220);

        const slotName = (await page.locator('#item-slot-name').textContent())?.trim() || '';
        if (wantedPowers.includes(slotName)) {
          const alreadyHave = Boolean(capturedPowers[slotName]);
          if (!alreadyHave) {
            // Capturar momento previo + activación real con Espacio + efecto visual en pista
            const tBefore = Math.max(rec.readySec + 0.5, elapsedSec() - 0.9);
            await page.keyboard.press('Space');
            const tFire = elapsedSec();
            await sleep(2900);
            const tAfter = elapsedSec();
            capturedPowers[slotName] = { name: slotName, start: tBefore, fire: tFire, end: tAfter };
            console.log(`  ⚡ Poder capturado (${Object.keys(capturedPowers).length}/5): ${slotName} [${tBefore.toFixed(1)}s - ${tAfter.toFixed(1)}s]`);
          } else {
            // Usar el poder repetido inmediatamente para liberar el slot y recoger el siguiente cubo ?
            await page.keyboard.press('Space');
            await sleep(450);
          }
        }
      }

      await page.keyboard.up('ArrowUp');
      const file = await rec.finishAndSave('take3_powers.webm');
      manifest.scenes.powers = { file, clips: Object.values(capturedPowers) };
    }

    // =========================================================================
    // ESCENA 5 (CARRERA EN ACCIÓN 3 VUELTAS) + ESCENA 6 (GRAN FINAL Y PODIO)
    // =========================================================================
    {
      const rec = await openRecordedPage(browser, 'Escenas 5 y 6 (Carrera 3 Vueltas + Podio Final)');
      const { page, elapsedSec } = rec;

      // Elegir Mateo Blitz en 5. Pista Aurora Turbo (estadio con público animado + auroras + 3 saltos!)
      await page.locator('#menu-racer-cards .racer-card').nth(0).click();
      await page.locator('#menu-track-cards .track-card').nth(4).click();
      await sleep(300);

      const countdownStart = elapsedSec();
      await page.locator('#btn-start-race').click();

      // Esperar fin de conteo regresivo 3-2-1-YA
      await page.waitForFunction(() => {
        const ov = document.getElementById('countdown-overlay');
        return ov && getComputedStyle(ov).display === 'none';
      }, { timeout: 10000 });
      const raceGoSec = elapsedSec();

      // Activar Piloto Auto para una carrera limpia a alta velocidad y disparar poderes reales en cuanto se recojan
      const autoBtn = page.locator('#btn-autopilot');
      if ((await autoBtn.textContent())?.includes('OFF')) {
        await autoBtn.click();
      }

      let lap2Sec = null;
      let lap3Sec = null;
      let finishSec = null;
      const powerFireSecs = [];
      const raceGuardStart = Date.now();

      while ((Date.now() - raceGuardStart) < 180000) {
        const lapText = (await page.locator('#hud-lap').textContent())?.trim() || '';
        if (!lap2Sec && lapText.startsWith('2')) {
          lap2Sec = elapsedSec();
          console.log(`  🏁 Entrando a Vuelta 2/3 en t=${lap2Sec.toFixed(1)}s`);
        }
        if (!lap3Sec && lapText.startsWith('3')) {
          lap3Sec = elapsedSec();
          console.log(`  🔥 Entrando a Vuelta 3/3 en t=${lap3Sec.toFixed(1)}s`);
        }

        // Si recoge un poder durante la carrera, dispararlo con Espacio para acción real!
        const slotName = (await page.locator('#item-slot-name').textContent())?.trim() || '';
        if (slotName && slotName !== 'Vacío' && slotName !== 'Girando...') {
          await page.keyboard.press('Space');
          powerFireSecs.push({ name: slotName, t: elapsedSec() });
          console.log(`  💥 Poder usado en carrera: ${slotName} en t=${elapsedSec().toFixed(1)}s`);
          await sleep(400);
        }

        const finished = await page.locator('#finish-modal').isVisible();
        if (finished) {
          finishSec = elapsedSec();
          console.log(`  🏆 ¡Carrera de 3 vueltas finalizada en t=${finishSec.toFixed(1)}s!`);
          break;
        }
        await sleep(250);
      }

      // Mantener la tabla de posiciones final visible 6.5s para el gran cierre
      await sleep(6500);
      const podiumEndSec = elapsedSec();

      const file = await rec.finishAndSave('take4_full_race_and_final.webm');
      manifest.scenes.raceAndFinal = {
        file,
        countdownStart,
        raceGoSec,
        lap2Sec,
        lap3Sec,
        finishSec,
        podiumEndSec,
        powerFireSecs,
      };
    }

    fs.writeFileSync(path.join(RAW_DIR, 'manifest.json'), JSON.stringify(manifest, null, 2));
    console.log('✅ Todas las escenas grabadas con éxito. Manifest guardado.');
  } finally {
    await browser.close();
  }
}

main().catch((err) => {
  console.error('❌ Error en grabación Playwright:', err);
  process.exit(1);
});
