import argparse
from pathlib import Path
import struct


def encode_mz_filename(name: str, max_len: int = 16) -> bytes:
    """
    MZTヘッダのファイル名領域（17バイト: 0x01..0x11）向けに文字列を整形します。
    末尾に終端コード 0x0D を付け、残りを 0x20（スペース）で埋めます。
    """
    raw = name.upper().encode("ascii", errors="replace")[:max_len]
    buf = bytearray(b"\x20" * 17)
    buf[: len(raw)] = raw
    buf[len(raw)] = 0x0D
    return bytes(buf)


def make_mzt_header(
    data_size: int,
    load_addr: int = 0x0100,
    exec_addr: int = 0x0100,
    attr: int = 0x01,
    filename: str = "MZTFILE",
) -> bytes:
    """
    128バイトのMZTヘッダを構築します。
    - 0x00      : 属性 (1 byte)
    - 0x01..0x11: ファイル名 (17 bytes)
    - 0x12..0x13: 本体サイズ (uint16 LE)
    - 0x14..0x15: ロードアドレス (uint16 LE)
    - 0x16..0x17: 実行アドレス (uint16 LE)
    - 0x18..0x7F: 予約/コメント領域 (104 bytes)
    """
    if not (0 <= data_size <= 0xFFFF):
        raise ValueError("ファイルサイズが16ビット（0..65535バイト）を超えています。")

    header = bytearray(128)
    header[0x00] = attr & 0xFF
    header[0x01:0x12] = encode_mz_filename(filename)
    struct.pack_into(
        "<HHH",
        header,
        0x12,
        data_size,
        load_addr & 0xFFFF,
        exec_addr & 0xFFFF,
    )
    return bytes(header)


def convert_file_to_mzt(
    input_path: Path,
    mzt_path: Path,
    load_addr: int = 0x0100,
    exec_addr: int = 0x0100,
    attr: int = 0x01,
    filename: str | None = None,
) -> None:
    # テキスト/バイナリを区別せず、入力ファイルのバイト列をそのまま格納する
    file_bytes = input_path.read_bytes()
    mzt_name = filename if filename is not None else input_path.stem

    header = make_mzt_header(
        data_size=len(file_bytes),
        load_addr=load_addr,
        exec_addr=exec_addr,
        attr=attr,
        filename=mzt_name,
    )
    mzt_path.write_bytes(header + file_bytes)


def parse_byte(value: str) -> int:
    """10進数または0x付き16進数を、属性バイトとして読み込みます。"""
    try:
        number = int(value, 0)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(
            "属性は10進数または16進数（例: 1、0x01）で指定してください。"
        ) from exc

    if not 0 <= number <= 0xFF:
        raise argparse.ArgumentTypeError("属性は0～255（0x00～0xFF）で指定してください。")

    return number


def main() -> None:
    parser = argparse.ArgumentParser(
        description="任意のファイル（COM、TXT、BATなど）をMZ系 .MZT に変換します。",
        epilog="例: python file2mzt.py START.BAT START.MZT --attr 0x02"
    )
    parser.add_argument("input_file", type=Path, help="入力するファイル")
    parser.add_argument("output_mzt", type=Path, help="出力する .MZT ファイル")
    parser.add_argument(
        "--name", type=str, default=None,
        help="MZT内部のファイル名（最大16文字）"
    )
    parser.add_argument(
        "-a", "--attr", type=parse_byte, default=0x01, metavar="値",
        help="MZTの属性バイト（10進数または16進数。既定: 0x01）"
    )
    parser.add_argument(
        "--load", type=lambda x: int(x, 0), default=0x0100,
        help="ロードアドレス（既定: 0x0100）"
    )
    parser.add_argument(
        "--exec", dest="exec_addr", type=lambda x: int(x, 0), default=0x0100,
        help="実行アドレス（既定: 0x0100）"
    )

    args = parser.parse_args()

    convert_file_to_mzt(
        input_path=args.input_file,
        mzt_path=args.output_mzt,
        load_addr=args.load,
        exec_addr=args.exec_addr,
        attr=args.attr,
        filename=args.name,
    )

    print(
        f"生成完了: {args.output_mzt} "
        f"(本体 {args.input_file.stat().st_size} bytes + ヘッダ 128 bytes)"
    )


if __name__ == "__main__":
    main()
