#!/bin/bash
# coleta_site.sh — captura o estado completo do site do Unum
# Uso: ./coleta_site.sh  →  gera site_info.txt (rodar dentro de ~/unum/site)
# Diagnóstico primeiro, dump dos arquivos depois. Índice com números de linha no topo.

cd "$(dirname "$0")"
OUT="site_info.txt"
SITE="https://unum.profzabot.com.br"
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

dump_file() {
    if [ -f "$1" ]; then
        echo "--- $1 ---"
        cat "$1"
        echo
    fi
}

dump_tree() {
    while IFS= read -r f; do
        dump_file "$f"
    done
}

# status HTTP e destino de redirecionamento de uma URL
status_url() {
    curl -s -o /dev/null --max-time 15 \
         -w "%{http_code}  %{url_effective}  ->  %{redirect_url}\n" "$1"
}

sec() {
    echo ">>> $1"
}

{
# ============================================================
# PARTE 1 — DIAGNÓSTICO
# ============================================================

sec "GIT"
git fetch -q origin 2>/dev/null
echo "Branch atual: $(git branch --show-current)"
echo
echo "Alterações não commitadas:"
git status --short
echo
echo "Commits locais ainda não enviados (origin/main..HEAD):"
git log --oneline origin/main..HEAD 2>/dev/null
echo
echo "Últimos 5 commits (data local):"
git log -5 --date=format-local:'%Y-%m-%d %H:%M' --format='%h  %ad  %s'
echo
echo "Último deploy em gh-pages:"
git log -1 --date=format-local:'%Y-%m-%d %H:%M' --format='%h  %ad  %s' origin/gh-pages 2>/dev/null
echo
echo "Remotes:"
git remote -v
echo

sec "PUBLICAÇÃO (o que o Hugo deixa de fora)"
echo "Agora: $(date '+%Y-%m-%d %H:%M %Z')  |  UTC: $(date -u '+%Y-%m-%d %H:%M')"
echo
echo "Posts com data futura (hugo list future):"
hugo list future 2>&1
echo
echo "Rascunhos (hugo list drafts):"
hugo list drafts 2>&1
echo
echo "Expirados (hugo list expired):"
hugo list expired 2>&1
echo

sec "TESTE DE BUILD"
rm -rf public
hugo --minify 2>&1 | tail -10
echo

sec "BUILD LOCAL: SEO E METADADOS"
echo "URLs no sitemap:             $(grep -o '<loc>' public/sitemap.xml 2>/dev/null | wc -l)"
echo "Itens no RSS do boletim:     $(grep -o '<item>' public/boletim/index.xml 2>/dev/null | wc -l)"
echo "Páginas com noindex:         $(grep -rlE 'name="?robots"? content="?noindex' public --include='*.html' 2>/dev/null | wc -l)"
echo "Páginas sem og:image:        $(grep -rL 'og:image' public --include='*.html' 2>/dev/null | wc -l)"
echo "Restos do profzabot (#6168B9, #040d29): $(grep -rliE '6168b9|040d29' public static layouts 2>/dev/null | wc -l)"
echo "HTML cru omitido (goldmark): $(grep -rl 'raw HTML omitted' public --include='*.html' 2>/dev/null | wc -l)"
grep -rl 'raw HTML omitted' public --include='*.html' 2>/dev/null | sed 's/^/    /'
echo

sec "SITE NO AR: STATUS HTTP"
ULTIMA=$(ls content/boletim/[0-9]*.md 2>/dev/null | grep -v '/00\.md$' | sort -V | tail -1)
ULTIMA=$(basename "$ULTIMA" .md 2>/dev/null)
echo "Última edição do boletim no repositório: ${ULTIMA:-(nenhuma)}"
URLS=("$SITE/" "$SITE/boletim" "$SITE/boletim/" "$SITE/boletim/arquivo/" "$SITE/boletim/index.xml")
[ -n "$ULTIMA" ] && URLS+=("$SITE/boletim/$ULTIMA/")
URLS+=("$SITE/img/og-unum.png" "$SITE/img/unum-logo-email@2x.png" "$SITE/favicon.ico" "$SITE/apple-touch-icon.png" \
       "$SITE/pagina-que-nao-existe/" "http://unum.profzabot.com.br/" \
       "https://www.unum.profzabot.com.br/" "https://alexandrezabot.github.io/unum/")
for u in "${URLS[@]}"; do
    status_url "$u"
done
echo

sec "SITE NO AR: META ROBOTS, CANONICAL E OG"
for p in / /boletim/ /boletim/arquivo/; do
    html=$(curl -s --max-time 15 "$SITE$p")
    echo "$p"
    echo "  title:     $(echo "$html" | grep -oE '<title>[^<]*' | head -1 | sed 's/<title>//')"
    echo "  robots:    $(echo "$html" | grep -oE '<meta name="?robots"?[^>]*>' | head -1)"
    echo "  canonical: $(echo "$html" | grep -oE '<link rel="?canonical"?[^>]*>' | head -1)"
    echo "  og:image:  $(echo "$html" | grep -oE '<meta property="?og:image"? [^>]*>' | head -1)"
done
echo
echo "robots.txt no ar:"
curl -s --max-time 15 "$SITE/robots.txt"
echo
echo "URLs no sitemap no ar: $(curl -s --max-time 15 "$SITE/sitemap.xml" | grep -o '<loc>' | wc -l)"
echo

sec "DNS"
echo "unum.profzabot.com.br:     $(dig +short unum.profzabot.com.br | tr '\n' ' ')"
echo "www.unum.profzabot.com.br: $(dig +short www.unum.profzabot.com.br | tr '\n' ' ')"
echo

# ============================================================
# PARTE 2 — CONFIGURAÇÃO
# ============================================================

sec "SISTEMA E VERSÕES"
uname -a
echo "Hugo: $(hugo version)"
echo "Git: $(git --version)"
echo

sec "CONFIGURAÇÃO HUGO"
dump_file "hugo.toml"

sec "DEPLOY (GitHub Actions, CNAME, robots, gitignore, scripts)"
dump_file ".github/workflows/deploy.yml"
dump_file "static/CNAME"
dump_file "static/robots.txt"
dump_file ".gitignore"
dump_file "atualiza"
dump_file "nova_edicao"
echo "(teste_edicao: $(wc -l < teste_edicao 2>/dev/null) linhas, conteúdo omitido)"
echo

sec "ESTRUTURA DO SITE"
find . \
    -not -path './.git*' \
    -not -path './public*' \
    -not -path './resources*' \
    | sort
echo

sec "STATIC (arquivos e tamanhos)"
find static -type f -printf '%8s  %p\n' 2>/dev/null | sort -k2
echo

sec "ARCHETYPES"
find archetypes -name "*.md" 2>/dev/null | sort | dump_tree

# ============================================================
# PARTE 3 — DUMP DOS ARQUIVOS
# ============================================================

sec "CSS"
find static/css -name "*.css" 2>/dev/null | sort | dump_tree

sec "LAYOUTS (_default, boletim, partials, shortcodes, rss, 404)"
find layouts \( -name "*.html" -o -name "*.xml" \) 2>/dev/null | sort | dump_tree

sec "CONTEÚDO .md"
find content -name "*.md" 2>/dev/null | sort -V | dump_tree

} > "$TMP"

# ---------- cabeçalho + índice com números de linha do arquivo final ----------
mapfile -t SECOES < <(grep -n '^>>> ' "$TMP")
H=$(( 3 + 1 + 1 + ${#SECOES[@]} + 1 ))   # 3 linhas de título, branco, "ÍNDICE", entradas, branco

{
echo "============================================================"
echo "INFORMAÇÕES DO SITE UNUM — $(command date '+%Y-%m-%d %H:%M:%S')"
echo "============================================================"
echo
echo "ÍNDICE (linha no arquivo · seção)"
for s in "${SECOES[@]}"; do
    n=${s%%:*}
    t=${s#*:>>> }
    printf "  %6d  %s\n" $(( n + H )) "$t"
done
echo
cat "$TMP"
echo "============================================================"
echo "Arquivo gerado em: $(pwd)/$OUT"
echo "============================================================"
} > "$OUT"

echo "OK: $OUT gerado ($(wc -l < "$OUT") linhas, $(du -h "$OUT" | cut -f1))."
