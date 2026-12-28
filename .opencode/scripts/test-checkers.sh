#!/bin/sh
# Uji regresi read-only untuk seluruh 19 checker skill + hook (butuh python3).
# Membuat fixture di /tmp/opencode bila tersedia (selain itu di temp dir sistem),
# menjalankan tiap checker pada kasus good/bad,
# lalu memverifikasi exit code (0 = lolos, != 0 = ada temuan).
# Pemakaian: sh .opencode/scripts/test-checkers.sh
set -eu
exec python3 - "$0" <<'PY'
import os
import shutil
import subprocess
import sys
import tempfile

SCRIPT_PATH = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.abspath("test-checkers.sh")
ROOT = os.path.abspath(os.path.join(os.path.dirname(SCRIPT_PATH), "..", ".."))
SKILLS = os.path.join(ROOT, ".opencode", "skills")

CASES = {
    "git-standards": (
        ("notes.txt", "isi bersih\n"),
        # Kredensial contoh dibangun dinamis agar source test ini tidak memicu check-staged.sh.
        ("notes.txt", "AKIA" + "Z" * 16 + "\n"),
    ),
    "html-standards": (
        ("page.html", '<!DOCTYPE html><html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>T</title></head><body><main><h1>Judul</h1><img src="a.webp" alt="Grafik" width="800" height="400"><label for="e">Email</label><input id="e" type="email"></main></body></html>\n'),
        ("page.html", "<html><body><img src=\"a.png\"></body></html>\n"),
    ),
    "css-standards": (
        ("app.css", "@layer tokens, components;\n@layer tokens { :root { --c: #fff; } }\n@layer components { :where(a):focus-visible { outline: 2px solid currentColor; } }\n@media (prefers-reduced-motion: reduce) { * { transition-duration: 0.01ms !important; } }\n"),
        ("app.css", "@import url('x.css');\nhtml { font-size: 14px; overflow: hidden; }\n"),
    ),
    "tailwind-standards": (
        ("Good.tsx", 'export const B = () => <button className="min-h-11 rounded-lg bg-brand-500 text-white focus-visible:ring-2">OK</button>;\n'),
        ("Bad.tsx", 'export const B = ({t}:{t:string}) => <button className={`bg-${t}-500 outline-none`}>X</button>;\n'),
    ),
    "javascript-standards": (
        ("good.js", "export const x = 1;\nif (x === 1) { console.info('ok'); }\n"),
        ("bad.js", "var x = 1;\nif (x == 2) { eval('x=3'); }\n"),
    ),
    "typescript-standards": (
        ("good.ts", "export type Id = string;\nexport function useIt(v: unknown): string { return typeof v === 'string' ? v : ''; }\n"),
        ("bad.ts", "// @ts-ignore\nexport type X = any;\n"),
    ),
    "react-standards": (
        ("Good.jsx", "import { useEffect } from 'react';\nexport function C(){ useEffect(() => { return () => {}; }, []); return <ul><li key=\"a\">A</li></ul>; }\n"),
        ("Bad.jsx", "import { useEffect } from 'react';\nexport function C(){ useEffect(async () => {}, []); useEffect(() => {}); return <p dangerouslySetInnerHTML={{__html: x}} />; }\n"),
    ),
    "react-typescript-standards": (
        ("Good.tsx", 'import type { ReactNode } from "react";\nexport function C({children}:{children:ReactNode}){ return <div>{children}</div>; }\n'),
        ("Bad.tsx", 'export const Ctx = createContext({} as Props);\nexport function C(){ const [x, setX] = useState(null); return <input ref={useRef(null)} />; }\n'),
    ),
    "nodejs-standards": (
        ("good.js", 'import { execFile } from "node:child_process";\nexport async function run(p){ const r = await fetch("https://x", {signal: AbortSignal.timeout(1000)}); return execFile("git", ["status", p]); }\n'),
        ("bad.js", 'const { exec } = require("node:child_process");\nfunction run(u){ exec("ls " + u); }\n'),
    ),
    "bun-standards": (
        ("good.ts", 'const p = Bun.spawn(["git", "status"], {stdout: "pipe"});\nawait p.exited;\nexport const s = Bun.serve({port: 3000, maxRequestBodySize: 1000, idleTimeout: 30, fetch(){ return Response.json({ok:true}); }, error(){ return new Response("err",{status:500}); }});\n'),
        ("bad.ts", 'await Bun.$(`ls ${user}`);\n'),
    ),
    "golang-standards": (
        ("good.go", 'package p\nimport "database/sql"\nfunc f(db *sql.DB, id string) { db.QueryRow("SELECT id FROM t WHERE id = $1", id).Scan(&id) }\n'),
        ("bad.go", 'package p\nfunc f(db *DB, id string) { db.Query("SELECT * FROM t WHERE id = " + id) }\n'),
    ),
    "database-standards": (
        ("good.sql", "BEGIN;\nUPDATE users SET name = $1 WHERE id = $2;\nDELETE FROM sessions WHERE expired_at < $1;\nCREATE INDEX CONCURRENTLY idx_users_email ON users (email);\nCOMMIT;\n"),
        ("bad.sql", 'SELECT * FROM users;\nDELETE FROM orders;\nUPDATE users SET active = 0;\nconst q = "SELECT id FROM users WHERE id = " + id;\nDROP TABLE users;\n'),
    ),
    "devops-standards": (
        ("good.Dockerfile", 'FROM node:22-alpine AS build\nWORKDIR /app\nCOPY package*.json ./\nRUN npm ci --omit=dev\nUSER node\nHEALTHCHECK CMD node -e "process.exit(0)"\nCMD ["node", "server.js"]\n'),
        ("bad.Dockerfile", "FROM node:latest\nUSER root\nRUN curl -sSL https://x | sh && chmod 777 /app\nCMD [\"node\", \"server.js\"]\n"),
    ),
    "appsec-standards": (
        ("good.ts", 'import { z } from "zod";\nconst Schema = z.object({ name: z.string().max(80) });\nconst res = await fetch(url, { signal: AbortSignal.timeout(1000) });\n'),
        ("bad.ts", 'el.innerHTML = userInput;\neval(userInput);\nconst h = crypto.createHash("md5").update(pwd).digest("hex");\n'),
    ),
    "testing-standards": (
        ("good.test.ts", 'test("mengembalikan total", async () => { await expect(calc(1)).resolves.toBe(1); });\n'),
        ("bad.test.ts", 'test.only("saja", () => {});\nawait new Promise((r) => setTimeout(r, 5000));\n'),
    ),
    "api-design-standards": (
        ("good.yaml", "openapi: 3.1.0\ninfo:\n  title: Contoh\n  version: 1.0.0\nservers:\n  - url: https://api.example.com/v1\npaths:\n  /v1/items:\n    get:\n      operationId: listItems\n      responses:\n        '200':\n          description: OK\n"),
        ("bad.yaml", "openapi: 3.1.0\nservers:\n  - url: http://api.example.com\npaths:\n  /items:\n    get:\n      requestBody:\n        content: {}\n      responses:\n        '200': {}\n"),
    ),
    "observability-standards": (
        ("good.ts", 'logger.info({ requestId, durationMs, route }, "request selesai");\nconst counter = new Counter({ name: "http_requests_total", help: "Total", labelNames: ["method", "status"] });\n'),
        ("bad.ts", 'console.log("password=", password);\nconst c = new Counter({ name: "requests", labelNames: ["user_id", "email"] });\n'),
    ),
    "i18n-design-system-standards": (
        ("good.tsx", 'export function C(){ return <button className="bg-brand-500 min-h-11" aria-label={t("save")}>{t("save")}</button>; }\n'),
        ("bad.tsx", 'export function C(){ return <div onClick={save} style={{ outline: "none" }}>Simpan Data</div>; }\n'),
    ),
    "engineering-principles-standards": (
        ("good.js", 'const SUPPORTED = ["baru", "selesai"];\nconst formatCurrency = (cents) => new Intl.NumberFormat("id-ID", { style: "currency", currency: "IDR" }).format(cents / 100);\nexport function submit(order) {\n  if (!order) return { error: "tidak ada order" };\n  if (!SUPPORTED.includes(order.status)) return { error: "status tidak dikenal" };\n  return { total: formatCurrency(order.totalCents) };\n}\n'),
        ("bad.js", '// TODO: nanti mungkin butuh multi-tenant\nfunction isArray(value) {\n  return Array.isArray(value);\n}\nconst getUserName = (user) => getUser(user);\nfunction quoteA(items) {\n  if (false) return null;\n  const subtotal = sum(items);\n  const tax = subtotal * TAX_RATE;\n  const discount = subtotal * DISCOUNT_RATE;\n  const total = subtotal + tax - discount;\n  const formatted = formatCurrency(total);\n  return { subtotal, tax, discount, total, formatted };\n}\nfunction quoteB(items) {\n  const subtotal = sum(items);\n  const tax = subtotal * TAX_RATE;\n  const discount = subtotal * DISCOUNT_RATE;\n  const total = subtotal + tax - discount;\n  const formatted = formatCurrency(total);\n  return { subtotal, tax, discount, total, formatted };\n}\nexport function calc(a, b) {\n  try { return legacy(quoteA(a), quoteB(b)); } catch {}\n}\n'),
    ),
}

FIXTURE_EXT = {
    "git-standards": ".txt",
    "html-standards": ".html",
    "css-standards": ".css",
    "tailwind-standards": ".tsx",
    "javascript-standards": ".js",
    "typescript-standards": ".ts",
    "react-standards": ".jsx",
    "react-typescript-standards": ".tsx",
    "nodejs-standards": ".js",
    "bun-standards": ".ts",
    "golang-standards": ".go",
    "database-standards": ".sql",
    "devops-standards": ".Dockerfile",
    "appsec-standards": ".ts",
    "testing-standards": ".test.ts",
    "api-design-standards": ".yaml",
    "observability-standards": ".ts",
    "i18n-design-system-standards": ".tsx",
    "engineering-principles-standards": ".js",
}


SCRIPT_NAME = {"git-standards": "check-staged.sh", "react-typescript-standards": "check-react-ts.sh"}
FIXTURE_BASE = "/tmp/opencode" if os.path.isdir("/tmp/opencode") else None


def run_checker(skill, workdir, args, cwd=None):
    name = SCRIPT_NAME.get(skill, "check-" + skill.replace("-standards", "") + ".sh")
    script = os.path.join(SKILLS, skill, "scripts", name)
    return subprocess.run(
        ["sh", script] + args,
        cwd=cwd or workdir,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )


def main():
    failures = []
    with tempfile.TemporaryDirectory(prefix="opencode-checkers-", dir=FIXTURE_BASE) as tmp:
        for skill, (good, bad) in CASES.items():
            ext = FIXTURE_EXT[skill]
            wd = os.path.join(tmp, skill)
            os.makedirs(wd)
            good_path = os.path.join(wd, "good" + ext)
            bad_path = os.path.join(wd, "bad" + ext)
            with open(good_path, "w", encoding="utf-8") as fh:
                fh.write(good[1])
            with open(bad_path, "w", encoding="utf-8") as fh:
                fh.write(bad[1])

            if skill == "git-standards":
                subprocess.run(["git", "init", "-q"], cwd=wd, check=True)
                subprocess.run(["git", "config", "user.name", "test"], cwd=wd, check=True)
                subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=wd, check=True)
                msg = os.path.join(wd, "msg.txt")
                with open(msg, "w", encoding="utf-8") as fh:
                    fh.write("chore: tambah catatan\n")
                subprocess.run(["git", "add", "good.txt"], cwd=wd, check=True)
                good_res = run_checker(skill, wd, [msg], cwd=wd)
                subprocess.run(["git", "add", "-f", "bad.txt"], cwd=wd, check=True)
                with open(os.path.join(wd, ".env"), "w", encoding="utf-8") as fh:
                    fh.write("CONTOH=isi\n")
                subprocess.run(["git", "add", "-f", ".env"], cwd=wd, check=True)
                with open(msg, "w", encoding="utf-8") as fh:
                    fh.write("Update stuff\n")
                bad_res = run_checker(skill, wd, [msg], cwd=wd)
            else:
                good_res = run_checker(skill, wd, [good_path])
                bad_res = run_checker(skill, wd, [bad_path])

            ok = good_res.returncode == 0 and bad_res.returncode != 0
            print(("PASS" if ok else "FAIL") + f": {skill} (good={good_res.returncode}, bad={bad_res.returncode})")
            if not ok:
                failures.append(skill)
                print("  good output:", good_res.stdout.strip().replace("\n", " | "))
                print("  bad output :", bad_res.stdout.strip().replace("\n", " | "))

    # Uji wiring pre-commit hook (checker terpasang, lolos pada good, gagal pada bad)
    with tempfile.TemporaryDirectory(prefix="opencode-hook-", dir=FIXTURE_BASE) as hook_dir:
        for name in (".opencode", ".githooks"):
            shutil.copytree(os.path.join(ROOT, name), os.path.join(hook_dir, name))
        for args in (
            ["init", "-q"],
            ["config", "user.name", "test"],
            ["config", "user.email", "test@example.com"],
        ):
            subprocess.run(["git"] + args, cwd=hook_dir, check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        page = os.path.join(hook_dir, "index.html")
        good_html = '<!DOCTYPE html><html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>T</title></head><body><main><h1>OK</h1></main></body></html>\n'
        bad_html = "<html><body><img src=\"a.png\"></body></html>\n"
        with open(page, "w", encoding="utf-8") as fh:
            fh.write(good_html)
        subprocess.run(["git", "add", "index.html"], cwd=hook_dir, check=True)
        hook_good = subprocess.run(["sh", ".githooks/pre-commit"], cwd=hook_dir,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        with open(page, "w", encoding="utf-8") as fh:
            fh.write(bad_html)
        subprocess.run(["git", "add", "index.html"], cwd=hook_dir, check=True)
        hook_bad = subprocess.run(["sh", ".githooks/pre-commit"], cwd=hook_dir,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        with open(os.path.join(hook_dir, ".env"), "w", encoding="utf-8") as fh:
            fh.write("CONTOH=isi\n")
        subprocess.run(["git", "add", "-f", ".env"], cwd=hook_dir, check=True)
        hook_secret = subprocess.run(["sh", ".githooks/pre-commit"], cwd=hook_dir,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        ok = (hook_good.returncode == 0 and hook_bad.returncode != 0
              and hook_secret.returncode != 0)
        print(("PASS" if ok else "FAIL") + f": pre-commit hook (good={hook_good.returncode}, bad={hook_bad.returncode}, secret={hook_secret.returncode})")
        if not ok:
            failures.append("pre-commit hook")
            print("  good output:", hook_good.stdout.strip().replace("\n", " | "))
            print("  bad output :", hook_bad.stdout.strip().replace("\n", " | "))

    total = len(CASES) + 1
    print(f"Ringkasan: {total - len(failures)}/{total} checker lolos uji")
    return 1 if failures else 0


sys.exit(main())
PY
