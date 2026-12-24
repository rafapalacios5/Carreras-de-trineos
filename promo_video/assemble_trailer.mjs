/**
 * Editor y ensamblador cinematográfico del tráiler 1080p (16:9) con FFmpeg + overlays PNG.
 *
 * Lee `raw_recordings/manifest.json`, selecciona los mejores fragmentos de las 6 escenas,
 * renderiza títulos y lower-thirds con tipografía comercial (vía Playwright PNG transparente),
 * aplica cortes dinámicos y transiciones `xfade`, mezcla la banda sonora navideña + SFX,
 * y exporta el MP4 final en `../videos/carreras_de_trineos_trailer_1080p.mp4`.
 */

import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { execFileSync } from 'child_process';
import ffmpegPath from 'ffmpeg-static';
import { chromium } from 'playwright';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PROJECT_ROOT = path.dirname(__dirname);
const RAW_DIR = path.join(__dirname, 'raw_recordings');
const WORK_DIR = path.join(__dirname, 'work');
const OVERLAY_DIR = path.join(WORK_DIR, 'overlays');
const CLIPS_DIR = path.join(WORK_DIR, 'clips');
const OUT_DIR = path.join(PROJECT_ROOT, 'videos');
const FINAL_MP4 = path.join(OUT_DIR, 'carreras_de_trineos_trailer_1080p.mp4');

fs.rmSync(WORK_DIR, { recursive: true, force: true });
fs.mkdirSync(OVERLAY_DIR, { recursive: true });
fs.mkdirSync(CLIPS_DIR, { recursive: true });
fs.mkdirSync(OUT_DIR, { recursive: true });

function runFfmpeg(args, label = '') {
  try {
    execFileSync(ffmpegPath, ['-y', ...args], { stdio: 'pipe' });
  } catch (err) {
    console.error(`❌ Error FFmpeg (${label}):`, err.stderr?.toString() || err.message);
    throw err;
  }
}

/** Renderiza overlays cinematográficos transparentes 1920x1080 en PNG usando Playwright. */
async function renderTitleOverlays(specs) {
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });

  for (const spec of specs) {
    const html = `
      <!DOCTYPE html>
      <html>
      <head><meta charset="utf-8">
      <style>
        * { box-sizing: border-box; margin: 0; padding: 0; }
        html, body {
          width: 1920px; height: 1080px;
          background: transparent;
          font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", sans-serif;
          overflow: hidden;
        }
        .wrap {
          width: 100%; height: 100%;
          display: flex; flex-direction: column;
          justify-content: ${spec.position === 'center' ? 'center' : 'flex-end'};
          align-items: center;
          padding-bottom: ${spec.position === 'center' ? '0px' : '74px'};
        }
        .card {
          max-width: 1480px;
          padding: ${spec.position === 'center' ? '34px 56px' : '20px 44px'};
          border-radius: 26px;
          background: linear-gradient(135deg, rgba(8, 15, 34, 0.86), rgba(15, 23, 42, 0.78));
          border: 3px solid ${spec.accent || '#fbbf24'};
          box-shadow: 0 18px 50px rgba(0, 0, 0, 0.65), 0 0 32px ${spec.accent || '#fbbf24'}55;
          text-align: center;
        }
        .kicker {
          font-size: 22px;
          font-weight: 900;
          letter-spacing: 0.16em;
          text-transform: uppercase;
          color: ${spec.accent || '#38bdf8'};
          margin-bottom: 8px;
        }
        .headline {
          font-size: ${spec.position === 'center' ? '58px' : '42px'};
          font-weight: 900;
          line-height: 1.15;
          color: #ffffff;
          text-shadow: 0 5px 18px rgba(0, 0, 0, 0.8);
        }
        .sub {
          margin-top: 10px;
          font-size: 26px;
          font-weight: 700;
          color: #e2e8f0;
        }
      </style></head>
      <body>
        <div class="wrap">
          <div class="card">
            ${spec.kicker ? `<div class="kicker">${spec.kicker}</div>` : ''}
            <div class="headline">${spec.headline}</div>
            ${spec.sub ? `<div class="sub">${spec.sub}</div>` : ''}
          </div>
        </div>
      </body></html>
    `;
    await page.setContent(html);
    await page.screenshot({
      path: path.join(OVERLAY_DIR, `${spec.id}.png`),
      omitBackground: true,
    });
  }

  await browser.close();
}

/** Recorta un segmento 1920x1080 30fps con opcional acercamiento sutil y overlay con fade. */
function buildClip({ idx, srcFile, start, duration, overlayPng, zoom = false, overlayDelay = 0.25, overlayDur = null }) {
  const out = path.join(CLIPS_DIR, `clip_${String(idx).padStart(2, '0')}.mp4`);
  const dur = Math.max(1.4, duration);

  // Escalado 1920x1080 + opcional zoom cinematográfico suave (1.00 -> 1.07)
  const baseFilter = zoom
    ? `scale=2056:1156:flags=lanczos,crop=1920:1080:'(iw-1920)/2':'(ih-1080)/2',fps=30,format=rgba`
    : `scale=1920:1080:force_original_aspect_ratio=decrease,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:black,fps=30,format=rgba`;

  if (overlayPng) {
    const ovDur = overlayDur ?? Math.max(1.0, dur - overlayDelay - 0.2);
    const fadeOutStart = (overlayDelay + ovDur - 0.35).toFixed(2);
    const filter = [
      `[0:v]${baseFilter}[bg]`,
      `[1:v]format=rgba,fade=t=in:st=${overlayDelay.toFixed(2)}:d=0.35:alpha=1,fade=t=out:st=${fadeOutStart}:d=0.35:alpha=1[ov]`,
      `[bg][ov]overlay=0:0:shortest=1,format=yuv420p[v]`,
    ].join(';');

    runFfmpeg([
      '-ss', start.toFixed(2),
      '-t', dur.toFixed(2),
      '-i', srcFile,
      '-loop', '1',
      '-t', dur.toFixed(2),
      '-i', overlayPng,
      '-filter_complex', filter,
      '-map', '[v]',
      '-an',
      '-c:v', 'libx264',
      '-preset', 'fast',
      '-crf', '18',
      '-r', '30',
      out,
    ], `clip_${idx}`);
  } else {
    runFfmpeg([
      '-ss', start.toFixed(2),
      '-t', dur.toFixed(2),
      '-i', srcFile,
      '-vf', `${baseFilter},format=yuv420p`,
      '-an',
      '-c:v', 'libx264',
      '-preset', 'fast',
      '-crf', '18',
      '-r', '30',
      out,
    ], `clip_${idx}`);
  }
  return { file: out, duration: dur };
}

async function main() {
  const manifestPath = path.join(RAW_DIR, 'manifest.json');
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf-8'));

  console.log('🎨 Renderizando títulos cinematográficos PNG (1920x1080)...');
  const overlaySpecs = [
    {
      id: 'intro_title',
      position: 'center',
      accent: '#fbbf24',
      kicker: 'UN JUEGO DE RAFAELLA PALACIOS • GRAND PRIX NAVIDEÑO 3D',
      headline: 'CARRERAS DE TRINEOS',
      sub: '¡La carrera más emocionante de esta Navidad está por comenzar!',
    },
    {
      id: 'chars_title',
      position: 'bottom',
      accent: '#38bdf8',
      kicker: 'SELECCIÓN DE COMPETIDORES',
      headline: '6 corredores, 6 estilos y un solo campeón',
      sub: 'Modelos 3D creados en Blender • Colores y pilotos únicos',
    },
    {
      id: 'circuits_title',
      position: 'bottom',
      accent: '#4ade80',
      kicker: '5 MUNDOS INVERNALES',
      headline: '¡5 circuitos únicos llenos de desafíos!',
      sub: 'Glaciar Alpino • Bosque Nevado • Volcán Helado • Cañón de Cristal • Aurora Turbo',
    },
    { id: 'tr_0', position: 'bottom', accent: '#38bdf8', kicker: 'CIRCUITO 1 / 5', headline: 'Glaciar Alpino', sub: 'Óvalo alpino clásico • Rampas en rectas y paisaje soleado' },
    { id: 'tr_1', position: 'bottom', accent: '#4ade80', kicker: 'CIRCUITO 2 / 5', headline: 'Bosque Nevado', sub: 'Aldea navideña en "S" doble • Cabañas, mercados y muñecos de nieve' },
    { id: 'tr_2', position: 'bottom', accent: '#f97316', kicker: 'CIRCUITO 3 / 5', headline: 'Volcán Helado', sub: 'Figura en "8" con puente elevado • Atardecer de fuego y nieve' },
    { id: 'tr_3', position: 'bottom', accent: '#22d3ee', kicker: 'CIRCUITO 4 / 5', headline: 'Cañón de Cristal', sub: 'Triángulo glaciar • Agujas de hielo y monolitos flotantes' },
    { id: 'tr_4', position: 'bottom', accent: '#c084fc', kicker: 'CIRCUITO 5 / 5', headline: 'Pista Aurora Turbo', sub: 'Nochebuena bajo auroras boreales • Estadio con público animado' },
    {
      id: 'powers_title',
      position: 'bottom',
      accent: '#f472b6',
      kicker: 'BLOQUES DE PODERES (?)',
      headline: '¡Consigue poderes, ataca a tus rivales y cambia el rumbo de la carrera!',
      sub: '🍄 Turbo • ❄️ Bola Teledirigida • 🍌 Trampa • ⭐ Estrella • ⚡ Rayo',
    },
    { id: 'pw_turbo', position: 'bottom', accent: '#f97316', kicker: 'PODER ESPECIAL', headline: '🍄 Turbo Cohete', sub: '¡Explosión de velocidad máxima en pista!' },
    { id: 'pw_snowball', position: 'bottom', accent: '#38bdf8', kicker: 'PODER ESPECIAL', headline: '❄️ Bola de Nieve Teledirigida', sub: 'Persigue y hace girar al rival de adelante' },
    { id: 'pw_trap', position: 'bottom', accent: '#facc15', kicker: 'PODER ESPECIAL', headline: '🍌 Trampa Helada', sub: 'Bloquea el paso a los perseguidores' },
    { id: 'pw_star', position: 'bottom', accent: '#fbbf24', kicker: 'PODER ESPECIAL', headline: '⭐ Estrella Arcoíris', sub: 'Invencibilidad, velocidad y empuje total' },
    { id: 'pw_lightning', position: 'bottom', accent: '#a855f7', kicker: 'PODER ESPECIAL', headline: '⚡ Rayo Congelante', sub: 'Frena y encoge a todos tus rivales al instante' },
    {
      id: 'race_title',
      position: 'bottom',
      accent: '#ef4444',
      kicker: 'CARRERA EN ACCIÓN • 3 VUELTAS',
      headline: '¡Acelera al máximo, esquiva los obstáculos y lucha por el primer lugar!',
      sub: 'Conteo 3-2-1-¡YA! • Joystick • Saltos • Minimapa en vivo',
    },
    {
      id: 'final_title',
      position: 'bottom',
      accent: '#fbbf24',
      kicker: 'GRAN FINAL • PUNTOS ESTILO F1',
      headline: '¡Solo uno podrá conquistar el Grand Prix Navideño!',
      sub: 'Clasificación oficial de los 6 competidores',
    },
    {
      id: 'outro_card',
      position: 'center',
      accent: '#fbbf24',
      kicker: 'GRAND PRIX NAVIDEÑO 3D • 6 PILOTOS • 5 CIRCUITOS • 5 PODERES',
      headline: '🛷 CARRERAS DE TRINEOS',
      sub: 'Creado por Rafaella Palacios',
    },
  ];
  await renderTitleOverlays(overlaySpecs);

  const ovPath = (id) => path.join(OVERLAY_DIR, `${id}.png`);
  const segments = [];
  const sfxCues = [];
  let cursor = 0.0;
  const XFADE = 0.45;

  const pushSeg = (cfg, sfxKind = null, sfxOffset = 0.0) => {
    const idx = segments.length;
    const built = buildClip({ idx, ...cfg });
    if (sfxKind) {
      sfxCues.push({ t: Math.max(0, cursor + sfxOffset), kind: sfxKind });
    }
    segments.push(built);
    cursor += built.duration - (idx > 0 ? XFADE : 0);
  };

  // --- ESCENA 1: INTRODUCCIÓN (~7.5s) ---
  const intro = manifest.scenes.intro;
  pushSeg({
    srcFile: intro.file,
    start: intro.start,
    duration: Math.min(7.2, Math.max(5.5, intro.end - intro.start)),
    overlayPng: ovPath('intro_title'),
    overlayDelay: 0.5,
  }, 'whoosh', 0.2);

  // --- ESCENA 2: SELECCIÓN DE LOS 6 PERSONAJES (~15s total, ~2.5s por piloto) ---
  const chars = manifest.scenes.characters;
  chars.clips.forEach((c, i) => {
    const dur = Math.min(2.6, Math.max(2.1, c.end - c.start));
    pushSeg({
      srcFile: chars.file,
      start: c.start,
      duration: dur,
      overlayPng: i === 0 ? ovPath('chars_title') : null,
      zoom: i % 2 === 1,
    }, i === 0 ? 'whoosh' : null, 0.0);
  });

  // --- ESCENA 3: LOS 5 CIRCUITOS (~20s total: persecución + panorámica de cada circuito) ---
  const circuits = manifest.scenes.circuits;
  circuits.clips.forEach((tr, i) => {
    // Persecución
    pushSeg({
      srcFile: circuits.file,
      start: tr.chase.start,
      duration: 2.5,
      overlayPng: i === 0 ? ovPath('circuits_title') : ovPath(`tr_${i}`),
    }, 'whoosh', 0.0);

    // Panorámica (Aérea o Órbita 3D)
    const pan = (i % 2 === 0) ? tr.aerial : tr.orbit;
    pushSeg({
      srcFile: circuits.file,
      start: pan.start,
      duration: 1.9,
      overlayPng: i === 0 ? ovPath('tr_0') : null,
    });
  });

  // --- ESCENA 4: PODERES ESPECIALES (~17s total: todos los poderes capturados en vivo) ---
  const powerOverlayMap = {
    'Turbo Cohete': ['pw_turbo', 'turbo'],
    'Bola Teledirigida': ['pw_snowball', 'snowball'],
    'Trampa Helada': ['pw_trap', 'turbo'],
    'Estrella Arcoíris': ['pw_star', 'star'],
    'Rayo Congelante': ['pw_lightning', 'lightning'],
  };
  const powers = manifest.scenes.powers;
  powers.clips.forEach((pw, i) => {
    const [ovId, sfxKind] = powerOverlayMap[pw.name] || ['powers_title', 'turbo'];
    const dur = Math.min(3.5, Math.max(2.8, pw.end - pw.start));
    pushSeg({
      srcFile: powers.file,
      start: pw.start,
      duration: dur,
      overlayPng: i === 0 ? ovPath('powers_title') : ovPath(ovId),
      zoom: true,
    }, sfxKind, 0.65);
  });

  // --- ESCENA 5: CARRERA EN ACCIÓN (~19s dinámicos: 3-2-1-YA + Vuelta 1 + Vuelta 2 + Vuelta 3) ---
  const rf = manifest.scenes.raceAndFinal;
  // 5A: Conteo regresivo 3, 2, 1, ¡YA! + salida explosiva de los 6 competidores
  pushSeg({
    srcFile: rf.file,
    start: rf.countdownStart,
    duration: 5.8,
    overlayPng: ovPath('race_title'),
    overlayDelay: 2.5,
  }, 'countdown', 0.15);

  // 5B: Acción Vuelta 1/3 (adelantamientos y rampas)
  pushSeg({
    srcFile: rf.file,
    start: rf.raceGoSec + 9.0,
    duration: 4.2,
    overlayPng: null,
    zoom: true,
  }, 'whoosh', 0.0);

  // 5C: Vuelta 2/3 en acción (minimapa + poderes + público animado)
  if (rf.lap2Sec) {
    pushSeg({
      srcFile: rf.file,
      start: Math.max(rf.raceGoSec + 15, rf.lap2Sec - 0.5),
      duration: 4.5,
      overlayPng: null,
    }, 'turbo', 1.2);
  }

  // 5D: Última vuelta 3/3 (clímax acelerado hacia la meta)
  if (rf.lap3Sec) {
    pushSeg({
      srcFile: rf.file,
      start: Math.max(rf.raceGoSec + 25, rf.lap3Sec - 0.5),
      duration: 4.8,
      overlayPng: null,
      zoom: true,
    }, 'star', 0.5);
  }

  // --- ESCENA 6: GRAN FINAL (Llegada + Tabla de 6 competidores + Cierre comercial) ---
  const finStart = rf.finishSec ? Math.max(rf.raceGoSec + 30, rf.finishSec - 2.2) : Math.max(0, rf.podiumEndSec - 8.5);
  pushSeg({
    srcFile: rf.file,
    start: finStart,
    duration: 7.5,
    overlayPng: ovPath('final_title'),
    overlayDelay: 2.2,
  }, 'fanfare', 2.0);

  // Cierre comercial sobre la órbita celebratoria del ganador
  pushSeg({
    srcFile: rf.file,
    start: Math.max(0, rf.podiumEndSec - 4.0),
    duration: 3.8,
    overlayPng: ovPath('outro_card'),
    overlayDelay: 0.25,
  });

  // Guardar timeline para el sintetizador de música y SFX
  const totalDuration = cursor + XFADE;
  fs.writeFileSync(
    path.join(WORK_DIR, 'timeline.json'),
    JSON.stringify({ totalDuration, segmentCount: segments.length, sfxCues }, null, 2)
  );
  console.log(`🎞️  Timeline calculado: ${segments.length} clips, duración total ~${totalDuration.toFixed(1)}s`);

  // Generar pista musical navideña + SFX sincronizados
  console.log('🎵 Sintetizando música navideña original + SFX sincronizados...');
  execFileSync('python3', [path.join(__dirname, 'generate_audio.py')], { stdio: 'inherit' });

  // Encadenar todos los clips con transiciones `xfade` suaves en FFmpeg
  console.log('🎬 Ensamblando tráiler final 1920x1080 MP4 con transiciones y audio...');
  const inputs = [];
  segments.forEach((s) => {
    inputs.push('-i', s.file);
  });
  const audioIdx = segments.length;
  inputs.push('-i', path.join(WORK_DIR, 'trailer_audio.wav'));

  const transitions = ['fade', 'smoothleft', 'fade', 'slideleft', 'fade', 'wipeleft'];
  const filterParts = [];
  let accDur = segments[0].duration;
  let prevLabel = '0:v';

  for (let i = 1; i < segments.length; i++) {
    const offset = Math.max(0, accDur - XFADE);
    const trans = transitions[i % transitions.length];
    const outLabel = i === segments.length - 1 ? 'vout' : `vx${i}`;
    filterParts.push(`[${prevLabel}][${i}:v]xfade=transition=${trans}:duration=${XFADE}:offset=${offset.toFixed(3)}[${outLabel}]`);
    prevLabel = outLabel;
    accDur = offset + segments[i].duration;
  }

  runFfmpeg([
    ...inputs,
    '-filter_complex', filterParts.join(';'),
    '-map', '[vout]',
    '-map', `${audioIdx}:a`,
    '-c:v', 'libx264',
    '-profile:v', 'high',
    '-pix_fmt', 'yuv420p',
    '-preset', 'medium',
    '-crf', '21',
    '-r', '30',
    '-c:a', 'aac',
    '-b:a', '192k',
    '-shortest',
    '-movflags', '+faststart',
    FINAL_MP4,
  ], 'final_trailer');

  const stat = fs.statSync(FINAL_MP4);
  console.log(`✅ TRÁILER EXPORTADO: ${FINAL_MP4} (${(stat.size / (1024 * 1024)).toFixed(2)} MB, ~${accDur.toFixed(1)}s)`);
}

main().catch((err) => {
  console.error('❌ Error ensamblando tráiler:', err);
  process.exit(1);
});
