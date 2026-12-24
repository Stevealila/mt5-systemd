"""MT5 bridge server. Runs under Windows Python inside Wine.

It exposes a fixed list of MetaTrader5 calls on 127.0.0.1. There is no password:
any program on this machine can connect and send orders.
"""
import argparse
import datetime as dt
import socket
import threading
import traceback

import numpy as np  # type: ignore
import MetaTrader5 as mt5  # type: ignore

from protocol import recv_msg, send_msg

ALLOWED = {
    "ping",
    "initialize", "login", "shutdown", "last_error", "version",
    "terminal_info", "account_info",
    "symbol_info", "symbol_info_tick", "symbol_select", "symbols_get",
    "copy_rates_range", "copy_rates_from", "copy_rates_from_pos",
    "copy_ticks_range", "copy_ticks_from",
    "order_check", "order_send",
    "positions_get", "orders_get",
    "history_deals_get", "history_orders_get",
}

# Arguments that may arrive as the name of an mt5.* constant.
_CONST_ARGS = {"timeframe", "flags", "action", "type", "type_filling", "type_time"}

_MT5_LOCK = threading.Lock()  # the MetaTrader5 library is not thread-safe
_INIT_ARGS = None             # last good initialize(), used to reconnect
_IPC_DEAD = -10004            # link to the terminal is broken


def _log(msg):
    print(f"[mt5-bridge] {msg}", flush=True)


def _coerce(value):
    if isinstance(value, dict):
        if "__dt__" in value:
            return dt.datetime.fromtimestamp(value["__dt__"], tz=dt.timezone.utc)
        if "__const__" in value:
            return getattr(mt5, value["__const__"])
        return {k: _coerce_named(k, v) for k, v in value.items()}
    if isinstance(value, list):
        return [_coerce(v) for v in value]
    return value


def _coerce_named(key, value):
    if key in _CONST_ARGS and isinstance(value, str) and hasattr(mt5, value):
        return getattr(mt5, value)
    return _coerce(value)


def _plain(v):
    if isinstance(v, np.generic):
        return v.item()
    if hasattr(v, "_asdict"):
        return {k: _plain(x) for k, x in v._asdict().items()}
    if isinstance(v, (list, tuple)):
        return [_plain(x) for x in v]
    return v


def _serialize(obj):
    """Return (json_value, blob). numpy arrays travel as a raw buffer."""
    if isinstance(obj, np.ndarray):
        header = {"__ndarray__": True, "dtype": obj.dtype.descr, "shape": list(obj.shape)}
        return header, obj.tobytes()
    return _plain(obj), b""


def handle(req):
    global _INIT_ARGS
    method = req.get("method")
    if method not in ALLOWED:
        raise ValueError(f"method not allowed: {method!r}")
    if method == "ping":
        return {"pong": True}  # answers even while MT5 is busy

    fn = getattr(mt5, method)
    args = [_coerce(a) for a in req.get("args", [])]
    kwargs = {k: _coerce_named(k, v) for k, v in req.get("kwargs", {}).items()}

    def invoke():
        # order_send rejects an empty kwargs next to a positional argument.
        return fn(*args, **kwargs) if kwargs else fn(*args)

    with _MT5_LOCK:
        result = invoke()
        if method == "initialize" and result:
            _INIT_ARGS = (args, kwargs)
        elif result is None and _INIT_ARGS and method not in ("shutdown", "last_error"):
            err = mt5.last_error()
            if err and err[0] == _IPC_DEAD:
                _log(f"{method} hit {err}, reconnecting")
                mt5.shutdown()
                init_args, init_kwargs = _INIT_ARGS
                # Never resend an order: a doubled order is worse than a failed one.
                if mt5.initialize(*init_args, **init_kwargs) and method != "order_send":
                    result = invoke()
    return result


def _serve_conn(conn):
    with conn:
        while True:
            try:
                req, _ = recv_msg(conn)
            except (ConnectionError, ValueError):
                return
            try:
                header, blob = _serialize(handle(req))
                send_msg(conn, {"ok": True, "result": header}, blob)
            except Exception as e:  # report it and keep the connection
                send_msg(conn, {
                    "ok": False,
                    "error": f"{type(e).__name__}: {e}",
                    "trace": traceback.format_exc(),
                })


def serve(port):
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.bind(("127.0.0.1", port))
    srv.listen(8)
    _log(f"listening on 127.0.0.1:{port}")
    while True:
        conn, _ = srv.accept()
        threading.Thread(target=_serve_conn, args=(conn,), daemon=True).start()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=18812)
    serve(ap.parse_args().port)
