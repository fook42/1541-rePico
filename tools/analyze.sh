#!/bin/bash

# Static Code Analysis Script
# Runs Cppcheck and clang-tidy locally

set -euo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
REPORT_DIR="$PROJECT_ROOT/analysis-reports"
BUILD_DIR="$PROJECT_ROOT/build-analysis"
ANALYSIS_COMPILE_COMMANDS="$BUILD_DIR/compile_commands.analysis.json"

# Terminal output colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Output helpers
print_header() {
    echo -e "${BLUE}=== $1 ===${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

collect_gcc_system_includes() {
    local cc_bin="$1"
    local -n out_ref=$2

    if ! command -v "$cc_bin" &> /dev/null; then
        return
    fi

    mapfile -t out_ref < <(
        "$cc_bin" -E -x c - -v < /dev/null 2>&1 | \
        awk '
            /#include <...> search starts here:/ {capture=1; next}
            /End of search list\./ {capture=0}
            capture {
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
                if (length($0) > 0) print $0
            }
        '
    )
}

# Show usage
usage() {
    cat << EOF
Static Code Analysis for 1541-rePico

Usage: $0 [OPTIONS]

Options:
    --help              Show this help
    --cppcheck          Run Cppcheck only
    --clang-tidy        Run clang-tidy only
    --reports           Generate HTML/XML reports
    --all               Run both tools and generate reports
    --report-dir DIR    Write reports to DIR
    --verbose           Verbose output

Examples:
    $0                  # Run both tools
    $0 --all            # Run both tools and generate reports
    $0 --cppcheck       # Run Cppcheck only
    $0 --clang-tidy     # Run clang-tidy only

EOF
    exit 0
}

# Default values
RUN_CPPCHECK=true
RUN_CLANG_TIDY=true
GENERATE_REPORTS=false
VERBOSE=false

# Process arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --help)
            usage
            ;;
        --cppcheck)
            RUN_CPPCHECK=true
            RUN_CLANG_TIDY=false
            shift
            ;;
        --clang-tidy)
            RUN_CPPCHECK=false
            RUN_CLANG_TIDY=true
            shift
            ;;
        --reports)
            GENERATE_REPORTS=true
            shift
            ;;
        --all)
            RUN_CPPCHECK=true
            RUN_CLANG_TIDY=true
            GENERATE_REPORTS=true
            shift
            ;;
        --report-dir)
            if [[ $# -lt 2 ]]; then
                print_error "--report-dir requires a directory"
                exit 1
            fi
            REPORT_DIR="$2"
            shift 2
            ;;
        --verbose)
            VERBOSE=true
            shift
            ;;
        *)
            print_error "Unknown option: $1"
            usage
            ;;
    esac
done

# Switch to project root
cd "$PROJECT_ROOT"

# Create report directory
mkdir -p "$REPORT_DIR"

if [[ "$REPORT_DIR" != /* ]]; then
    REPORT_DIR="$PROJECT_ROOT/$REPORT_DIR"
    mkdir -p "$REPORT_DIR"
fi

if [[ -n "${PICO_SDK_PATH:-}" ]]; then
    RESOLVED_PICO_SDK_PATH="$PICO_SDK_PATH"
elif [[ -d "$PROJECT_ROOT/build/pico-sdk" ]]; then
    RESOLVED_PICO_SDK_PATH="$PROJECT_ROOT/build/pico-sdk"
else
    print_error "PICO_SDK_PATH is not set and $PROJECT_ROOT/build/pico-sdk does not exist"
    exit 1
fi

if [[ ! -f "$RESOLVED_PICO_SDK_PATH/pico_sdk_init.cmake" ]]; then
    print_error "Invalid PICO_SDK_PATH: $RESOLVED_PICO_SDK_PATH (pico_sdk_init.cmake is missing)"
    exit 1
fi

export PICO_SDK_PATH="$RESOLVED_PICO_SDK_PATH"
print_success "PICO_SDK_PATH: $PICO_SDK_PATH"

print_header "Preparation"
if ! command -v cmake &> /dev/null; then
    print_error "cmake is not installed"
    exit 1
fi
print_success "Generating compilation database with CMake..."
mkdir -p "$BUILD_DIR"
cmake -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_EXPORT_COMPILE_COMMANDS=TRUE \
      -DPICO_SDK_PATH="$PICO_SDK_PATH" \
      -S "$PROJECT_ROOT/firmware" \
      -B "$BUILD_DIR" \
      -G Ninja > /dev/null

if [[ ! -f "$BUILD_DIR/compile_commands.json" ]]; then
    print_error "Failed to generate compile_commands.json"
    exit 1
fi
print_success "Compilation database generated: $BUILD_DIR/compile_commands.json"

print_success "Generating headers from the bundled PRG files..."
cmake --build "$BUILD_DIR" --parallel \
      --target GenSelector GenMenuC64 GenMenuC64Dtv GenMenuC16 GenMenuP4 GenMenuVIC20 GenIntro GenFe3loader \
      > /dev/null

for generated_header in \
    boot_selector.h c64_menu.h c64_menu_dtv.h c16_menu.h p4_menu.h \
    vic20_menu.h c64_intro.h fe3loader.h; do
    if [[ ! -f "$PROJECT_ROOT/firmware/include/$generated_header" ]]; then
        print_error "Generated header is missing: firmware/include/$generated_header"
        exit 1
    fi
done
print_success "Generated headers are available"

if ! command -v python3 &> /dev/null; then
    print_error "python3 is not installed"
    exit 1
fi

python3 - "$BUILD_DIR/compile_commands.json" "$ANALYSIS_COMPILE_COMMANDS" "$PROJECT_ROOT/firmware/" <<'PY'
import json
import os
import shlex
import subprocess
import sys

in_path, out_path, firmware_root = sys.argv[1:4]
with open(in_path, "r", encoding="utf-8") as f:
    entries = json.load(f)

firmware_root = os.path.normpath(firmware_root)

def keep(entry):
    file_path = os.path.normpath(entry.get("file", ""))
    if not file_path.startswith(firmware_root):
        return False
    if "/no-OS-FatFS-SD-SDIO-SPI-RPi-Pico/" in file_path:
        return False
    if "/build/pico-sdk/" in file_path:
        return False
    return file_path.endswith(".c")

def gcc_system_includes():
    cmd = ["arm-none-eabi-gcc", "-E", "-x", "c", "-", "-v"]
    try:
        p = subprocess.run(cmd, input="", text=True, capture_output=True, check=False)
    except FileNotFoundError:
        return []
    out = (p.stdout or "") + (p.stderr or "")
    lines = out.splitlines()
    include_paths = []
    capture = False
    for line in lines:
        if "#include <...> search starts here:" in line:
            capture = True
            continue
        if "End of search list." in line:
            break
        if capture:
            pth = line.strip()
            if pth and os.path.isdir(pth):
                include_paths.append(pth)
    return include_paths

def normalize_entry(entry, extra_include_paths):
    if "arguments" in entry and isinstance(entry["arguments"], list):
        argv = list(entry["arguments"])
    else:
        argv = shlex.split(entry.get("command", ""))

    normalized = []
    i = 0
    while i < len(argv):
        tok = argv[i]
        if tok == "-isystem" and i + 1 < len(argv):
            normalized.extend(["-I", argv[i + 1]])
            i += 2
            continue
        if tok.startswith("-isystem"):
            normalized.append("-I" + tok[len("-isystem"):])
            i += 1
            continue
        normalized.append(tok)
        i += 1

    existing_i = {t[2:] for t in normalized if t.startswith("-I") and len(t) > 2}
    for pth in extra_include_paths:
        if pth not in existing_i:
            normalized.append(f"-I{pth}")

    if "arguments" in entry and isinstance(entry["arguments"], list):
        entry["arguments"] = normalized
        entry.pop("command", None)
    else:
        entry["command"] = shlex.join(normalized)
    return entry

extra_includes = gcc_system_includes()
filtered = [normalize_entry(dict(e), extra_includes) for e in entries if keep(e)]

with open(out_path, "w", encoding="utf-8") as f:
    json.dump(filtered, f, indent=2)
    f.write("\n")

print(f"filtered entries: {len(filtered)}; extra include paths: {len(extra_includes)}")
PY

if [[ ! -s "$ANALYSIS_COMPILE_COMMANDS" ]]; then
    print_error "Filtered compilation database is empty: $ANALYSIS_COMPILE_COMMANDS"
    exit 1
fi
print_success "Analysis compilation database: $ANALYSIS_COMPILE_COMMANDS"
echo ""

# Run Cppcheck
if [ "$RUN_CPPCHECK" = true ]; then
    print_header "Cppcheck analysis"
    
    if ! command -v cppcheck &> /dev/null; then
        print_error "cppcheck is not installed"
        exit 1
    fi
    
    print_success "$(cppcheck --version)"
    
    # Run Cppcheck
    if [ "$VERBOSE" = true ]; then
        cppcheck --enable=all \
                 --check-level=exhaustive \
                 --project="$ANALYSIS_COMPILE_COMMANDS"
    else
        cppcheck --enable=all \
                 --output-file="$REPORT_DIR/cppcheck-report.xml" \
                 --xml --xml-version=2 \
                 --check-level=exhaustive \
                 --project="$ANALYSIS_COMPILE_COMMANDS" || true
        
        if [ -f "$REPORT_DIR/cppcheck-report.xml" ]; then
            ERROR_COUNT=$(grep -c '<error' "$REPORT_DIR/cppcheck-report.xml" 2>/dev/null || echo 0)
            if [ "$ERROR_COUNT" -gt 0 ]; then
                print_warning "$ERROR_COUNT findings found"
            else
                print_success "No findings, good job!"
            fi
        fi
    fi
    
    echo ""
fi

# Run clang-tidy
if [ "$RUN_CLANG_TIDY" = true ]; then
    print_header "clang-tidy analysis"
    
    if ! command -v clang-tidy &> /dev/null; then
        print_error "clang-tidy is not installed"
        exit 1
    fi
    
    print_success "clang-tidy $(clang-tidy --version 2>&1 | head -n1)"

    CLANG_TIDY_EXTRA_ARGS=()
    GCC_SYSTEM_INCLUDES=()
    collect_gcc_system_includes "arm-none-eabi-gcc" GCC_SYSTEM_INCLUDES
    if [[ ${#GCC_SYSTEM_INCLUDES[@]} -gt 0 ]]; then
        CLANG_TIDY_EXTRA_ARGS+=("--extra-arg=--target=arm-none-eabi")
        CLANG_TIDY_EXTRA_ARGS+=("--extra-arg=-Wall")
        CLANG_TIDY_EXTRA_ARGS+=("--extra-arg=-Warray-bounds")
        for inc in "${GCC_SYSTEM_INCLUDES[@]}"; do
            if [[ -d "$inc" ]]; then
                CLANG_TIDY_EXTRA_ARGS+=("--extra-arg=-isystem$inc")
            fi
        done
        print_success "clang-tidy uses ${#GCC_SYSTEM_INCLUDES[@]} GCC system include paths"
    else
        print_warning "Could not determine GCC system include paths automatically"
    fi
    
    # Run clang-tidy
    mapfile -t C_FILES < <(find firmware/src firmware/include -name "*.c" -type f | sort)
    FILE_COUNT=${#C_FILES[@]}
    
    if [ "$FILE_COUNT" -eq 0 ]; then
        print_warning "No C files found"
    else
        print_success "Found $FILE_COUNT C files"
        
        if [ "$VERBOSE" = true ]; then
            clang-tidy -p "$BUILD_DIR" "${CLANG_TIDY_EXTRA_ARGS[@]}" "${C_FILES[@]}" 2>&1 || true
        else
            clang-tidy -p "$BUILD_DIR" "${CLANG_TIDY_EXTRA_ARGS[@]}" "${C_FILES[@]}" 2>&1 | tee "$REPORT_DIR/clang-tidy-report.txt" || true
            
            if [ -f "$REPORT_DIR/clang-tidy-report.txt" ]; then
                # Count actual findings, excluding generic clang-tidy error lines
                ISSUE_COUNT=$(awk '/warning:|note:/ {count++} END {print count+0}' "$REPORT_DIR/clang-tidy-report.txt")
                ERROR_COUNT=$(awk '/error:/ && $0 !~ /file not found/ && $0 !~ /error generated/ {count++} END {print count+0}' "$REPORT_DIR/clang-tidy-report.txt")
                
                if [ "$ISSUE_COUNT" -gt 0 ] || [ "$ERROR_COUNT" -gt 0 ]; then
                    print_warning "Found $ISSUE_COUNT warnings and $ERROR_COUNT errors"
                    echo ""
                    echo "Details:"
                    echo "--------"
                    grep -E "^/.*\.(c|h):" "$REPORT_DIR/clang-tidy-report.txt" | head -20 || true
                else
                    print_success "No findings"
                fi
            fi
        fi
    fi
    
    echo ""
fi

# Generate HTML reports
if [ "$GENERATE_REPORTS" = true ]; then
    print_header "Generate reports"
    
    if [ -f "$REPORT_DIR/cppcheck-report.xml" ]; then
        print_success "Generating HTML report..."
        python3 "$SCRIPT_DIR/generate_report.py" \
                "$REPORT_DIR/cppcheck-report.xml" \
                "$REPORT_DIR/cppcheck-report.html"
        print_success "Report available: $REPORT_DIR/cppcheck-report.html"
    fi
    
    echo ""
fi

# Zusammenfassung
print_header "Summary"
print_success "Analysis complete"
echo ""
echo "Reports available in: $REPORT_DIR"
ls -lh "$REPORT_DIR" 2>/dev/null || echo "No reports found"
