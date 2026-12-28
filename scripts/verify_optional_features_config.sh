#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
CONFIG_FILE="${1:?Usage: $0 <generated-kernel-config>}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

check_config() {
    local symbol="$1" expected="$2" actual
    actual="$("$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --state "$symbol")"
    [[ "$actual" == "$expected" ]] ||
        die "Requested CONFIG_${symbol}=${expected}, but final .config has ${actual:-undefined}; Kconfig dependency or source support is unavailable"
}

check_config_disabled() {
    local symbol="$1"
    local actual

    actual="$("$KERNEL_DIR/scripts/config" \
        --file "$CONFIG_FILE" --state "$symbol" || true)"

    [[ "$actual" == "n" || -z "$actual" ]] ||
        die "Expected CONFIG_${symbol} to be disabled, but final .config has ${actual}"
}


case "${LTO_MODE:-default}" in
    default) ;;
    thin)
        check_config LTO_CLANG_THIN y
        check_config LTO_CLANG_FULL n
        ;;
    *) die "Invalid LTO_MODE '${LTO_MODE}'" ;;
esac

case "${PERFORMANCE_PROFILE:-balanced}" in
    balanced) check_config KSM y ;;
    performance) check_config SCHEDSTATS n ;;
    none) ;;
    *) die "Invalid PERFORMANCE_PROFILE '${PERFORMANCE_PROFILE}'" ;;
esac

if [[ "${MEMORY_PROFILE:-default}" == expanded ]]; then
    check_config SWAP y
    check_config KSM y
    check_config COMPACTION y
fi

if [[ "${STORAGE_PROFILE:-default}" == expanded ]]; then
    check_config MQ_IOSCHED_DEADLINE y
    check_config MQ_IOSCHED_KYBER y
    check_config IOSCHED_BFQ y
    check_config NTFS3_FS y
fi

if [[ "${NETWORK_PROFILE:-default}" == expanded ]]; then
    check_config TCP_CONG_BBR y
    check_config TCP_CONG_CUBIC y
    check_config TCP_CONG_WESTWOOD y
fi

if [[ "${DEBUGGING_PROFILE:-default}" == expanded ]]; then
    check_config FTRACE y
    check_config FUNCTION_TRACER y
    check_config KPROBE_EVENTS y
    check_config KALLSYMS_ALL y
fi

check_config ZRAM_WRITEBACK "$([[ "${FEATURE_ZRAM_WRITEBACK:-true}" == true ]] && echo y || echo n)"

if [[ "${FEATURE_IPV6_NAT_IPSET:-false}" == true ]]; then
    check_config IPV6 y
    check_config IP6_NF_IPTABLES y
    check_config IP6_NF_NAT y
    check_config IP_SET y
    check_config IP_SET_HASH_IP y
    check_config IP_SET_HASH_NET y
else
    check_config IP6_NF_NAT n
    if [[ "${FEATURE_DROIDSPACES:-false}" == true ]]; then
        check_config IP_SET y
        check_config IP_SET_HASH_IP y
        check_config IP_SET_HASH_NET y
    else
        check_config IP_SET n
    fi
fi

if [[ "${FEATURE_TTL:-false}" == true ]]; then
    check_config IP_NF_TARGET_TTL y
    check_config IP6_NF_TARGET_HL y
    check_config NETFILTER_XT_TARGET_HL y
else
    check_config IP_NF_TARGET_TTL n
    check_config IP6_NF_TARGET_HL n
    check_config NETFILTER_XT_TARGET_HL n
fi

if [[ "${FEATURE_DROIDSPACES:-false}" == true ]]; then
    for symbol in \
        SYSVIPC POSIX_MQUEUE IPC_NS PID_NS USER_NS DEVTMPFS \
        NETFILTER_XT_MATCH_ADDRTYPE NETFILTER_XT_TARGET_LOG \
        IP_NF_TARGET_REJECT IP6_NF_TARGET_REJECT NETFILTER_XT_MATCH_RECENT \
        IP_SET IP_SET_HASH_IP IP_SET_HASH_NET NETFILTER_XT_SET; do
        check_config "$symbol" y
    done
fi

# ---------------------------------------------------------
# NoMount verification
# ---------------------------------------------------------

if [[ "${FEATURE_NOMOUNT:-false}" == "true" ]]; then
    check_config NOMOUNT y
else
    check_config_disabled NOMOUNT
fi

# ---------------------------------------------------------
# SUSFS verification
# ---------------------------------------------------------

if [[ "${FEATURE_SUSFS:-true}" == "false" ]]; then
    case "${KSU:-next}" in
        next|finasu|sukisu)
            check_config KSU_SUSFS n

            if [[ "${KSU:-next}" == "sukisu" ]]; then
                check_config KSU_SUSFS_INLINE_HOOK n
            fi
            ;;

        kazesu)
            ;;

        bakasu)
            die "BakaSU's checked-in integration requires SUSFS"
            ;;

        *)
            die "Cannot verify SUSFS selection for root manager '${KSU}'"
            ;;
    esac
fi
