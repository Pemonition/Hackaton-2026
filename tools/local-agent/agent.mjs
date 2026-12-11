#!/usr/bin/env node
// SignalX "local agent" bridge — DEMO ONLY.
//
// Polls the Central for conversations waiting for a personalised follow-up and asks Claude, through the
// Claude Code CLI on the presenter's own PC (`claude -p`, his login), to write it. Every customer already got
// the instant template reply; this only adds a message. Production would call the Anthropic API with an API key.
//
// Env: SIGNALX_URL (default http://localhost:8080), SIGNALX_EMAIL, SIGNALX_PASSWORD (never logged or stored),
//      CLAUDE_MODEL (default haiku), CONCURRENCY (default 2), CLAUDE_BIN (default claude).
// Node >= 20, no dependencies. Ctrl+C stops cleanly.

import { spawn } from 'node:child_process';
import { tmpdir } from 'node:os';
import { pathToFileURL } from 'node:url';

const POLL_MS = 2000;
const CLAUDE_TIMEOUT_MS = 45_000;
const MAX_REPLY = 600;

export const SYSTEM_PROMPT = [
  'Você é o agente de atendimento da SignalX, um provedor de internet FICTÍCIO usado numa demonstração de hackathon.',
  'Escreva UMA mensagem de acompanhamento para o cliente, no estilo WhatsApp, em português do Brasil.',
  'Regras:',
  '- 1 a 3 frases curtas, humanas e calorosas; trate o cliente pelo primeiro nome.',
  '- Use SOMENTE os fatos fornecidos. Não invente causas, prazos, protocolos, valores nem nomes.',
  '- A previsão de normalização é uma estimativa: nunca prometa um horário como certo.',
  '- Diga que uma equipe humana está cuidando do problema.',
  '- Nunca peça senhas, dados de cartão, pagamentos ou dados pessoais.',
  '- Não repita literalmente a última mensagem da central; complemente, respondendo ao que o cliente disse.',
  '- Responda apenas com o texto da mensagem, sem aspas, sem markdown e sem explicações.',
].join('\n');

const SITUATIONS = {
  MASSIVE_INCIDENT: 'falha massiva confirmada na região do cliente',
  ISOLATED_OUTAGE: 'queda isolada (só a conexão deste cliente)',
  UNDER_ANALYSIS: 'falha em análise (ainda sem causa confirmada)',
  ONLINE: 'a conexão do cliente aparece normal no sistema',
};

const AUTHORS = { CUSTOMER: 'Cliente', CENTRAL: 'Central', SMS: 'SMS automático' };

/** Builds the user prompt from the facts the backend computed (nothing else). */
export function buildPrompt(item) {
  const facts = [
    `Cliente: ${item.customerLabel}`,
    `Perfil (fictício): ${item.persona}${item.personaDescription ? ` — ${item.personaDescription}` : ''}`,
    `Situação: ${SITUATIONS[item.situation] ?? item.situation ?? 'desconhecida'}`,
    item.incidentCode && `Ocorrência: ${item.incidentCode}`,
    item.causeLabel && `Causa provável: ${item.causeLabel}`,
    item.areas && `Áreas afetadas: ${item.areas}`,
    item.restoration && `Estimativa (não garantida): ${item.restoration}`,
    item.fieldTeam && `Equipe acionada: ${item.fieldTeam}`,
    `Aviso por SMS enviado antes do contato: ${item.smsNoticeSent ? 'sim' : 'não'}`,
    item.latestTeamUpdate && `Última atualização da equipe: ${item.latestTeamUpdate}`,
  ].filter(Boolean);
  const chat = (item.lines ?? []).map((line) => `${AUTHORS[line.from] ?? line.from}: ${line.text}`);
  return [
    'FATOS DO SISTEMA:',
    ...facts.map((fact) => `- ${fact}`),
    '',
    'CONVERSA ATÉ AGORA:',
    ...chat,
    '',
    'Escreva agora a próxima mensagem da central para este cliente.',
  ].join('\n');
}

/** Runs `claude -p` with the prompt on stdin; resolves to the trimmed text or rejects. */
export function askClaude(prompt, { bin = 'claude', model = 'haiku', timeoutMs = CLAUDE_TIMEOUT_MS } = {}) {
  return new Promise((resolve, reject) => {
    const args = [
      '-p',
      '--model', model,
      '--system-prompt', SYSTEM_PROMPT,
      '--tools', '',
      '--strict-mcp-config',
      '--no-session-persistence',
      '--safe-mode', // no CLAUDE.md, memory, skills, hooks or plugins: only this prompt
      '--output-format', 'text',
    ];
    // No shell: arguments are passed as-is and the prompt goes through stdin, never argv. The temp dir as cwd
    // keeps any project instructions (CLAUDE.md) out of the answer.
    const child = spawn(bin, args, { cwd: tmpdir(), windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] });
    let out = '';
    let err = '';
    const timer = setTimeout(() => {
      child.kill();
      reject(new Error(`timeout after ${timeoutMs / 1000}s`));
    }, timeoutMs);
    child.stdout.on('data', (chunk) => { out += chunk; });
    child.stderr.on('data', (chunk) => { err += chunk; });
    child.on('error', (error) => { clearTimeout(timer); reject(error); });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code !== 0) return reject(new Error(`claude exited ${code}: ${err.trim().slice(0, 200)}`));
      resolve(out.trim());
    });
    child.stdin.end(prompt);
  });
}

/** Keeps the reply plain and within the backend's limit. */
export function tidy(text) {
  let clean = text.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim();
  clean = clean.replace(/^["“](.*)["”]$/, '$1').trim();
  if (clean.length > MAX_REPLY) clean = `${clean.slice(0, MAX_REPLY - 1).replace(/\s+\S*$/, '')}…`;
  return clean;
}

class SignalX {
  constructor(baseUrl, email, password) {
    this.baseUrl = baseUrl.replace(/\/+$/, '');
    this.email = email;
    this.password = password;
    this.token = null;
  }

  async login() {
    const response = await fetch(`${this.baseUrl}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: this.email, password: this.password }),
    });
    if (!response.ok) throw new Error(`login failed (HTTP ${response.status})`);
    this.token = (await response.json()).accessToken;
  }

  async request(method, path, body, retried = false) {
    if (!this.token) await this.login();
    const response = await fetch(`${this.baseUrl}${path}`, {
      method,
      headers: { Authorization: `Bearer ${this.token}`, 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (response.status === 401 && !retried) {
      this.token = null;
      return this.request(method, path, body, true);
    }
    if (!response.ok) {
      const error = new Error(`${method} ${path} → HTTP ${response.status}`);
      error.status = response.status;
      throw error;
    }
    return response.status === 204 ? null : response.json();
  }
}

function log(message) {
  console.log(`[${new Date().toLocaleTimeString('pt-BR')}] ${message}`);
}

async function main() {
  const baseUrl = process.env.SIGNALX_URL || 'http://localhost:8080';
  const email = process.env.SIGNALX_EMAIL;
  const password = process.env.SIGNALX_PASSWORD;
  const model = process.env.CLAUDE_MODEL || 'haiku';
  const bin = process.env.CLAUDE_BIN || 'claude';
  const concurrency = Math.max(1, Number.parseInt(process.env.CONCURRENCY || '2', 10) || 2);
  if (!email || !password) {
    console.error('Set SIGNALX_EMAIL and SIGNALX_PASSWORD (the demo account) before starting.');
    process.exit(2);
  }

  const api = new SignalX(baseUrl, email, password);
  let running = true;
  let busy = 0;
  let sleepTimer = null;
  let wake = null;
  const stop = () => {
    if (!running) process.exit(130);
    running = false;
    log('Parando… (Ctrl+C de novo para sair já)');
    clearTimeout(sleepTimer);
    wake?.();
  };
  process.on('SIGINT', stop);
  process.on('SIGTERM', stop);

  await api.login();
  log(`Agente local conectado a ${baseUrl} (modelo ${model}, até ${concurrency} em paralelo). Ctrl+C para parar.`);

  const handle = async (item) => {
    const started = Date.now();
    try {
      const text = tidy(await askClaude(buildPrompt(item), { bin, model }));
      if (!text) throw new Error('empty answer');
      await api.request('POST', `/api/central/local-agent/replies/${encodeURIComponent(item.conversationId)}`, { text });
      log(`✓ ${item.customerLabel} (${((Date.now() - started) / 1000).toFixed(1)}s): ${text}`);
    } catch (error) {
      log(`× ${item.customerLabel}: ${error.message} (pulado; o modelo fixo já respondeu)`);
    } finally {
      busy--;
    }
  };

  while (running) {
    try {
      // max=0 when every slot is busy: claims nothing but keeps the panel's "connected" status fresh.
      const free = Math.max(0, concurrency - busy);
      const items = await api.request('GET', `/api/central/local-agent/pending?max=${free}`);
      for (const item of items) {
        busy++;
        handle(item);
      }
    } catch (error) {
      if (error.status === 404) log('O agente local está desligado no servidor (SIGNALX_LOCAL_AGENT_ENABLED=true).');
      else log(`Falha ao consultar a central: ${error.message}`);
    }
    await new Promise((resolve) => {
      wake = resolve;
      sleepTimer = setTimeout(resolve, POLL_MS);
    });
  }
  while (busy > 0) await new Promise((resolve) => setTimeout(resolve, 200));
  log('Agente local parado.');
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  main().catch((error) => {
    console.error(`Agente local: ${error.message}`);
    process.exit(1);
  });
}
