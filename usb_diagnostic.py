#!/usr/bin/env python3
"""Read-only macOS USB inventory and optional capture interface discovery.
Does not open or claim the DDJ USB device; does not intercept CoreMIDI output.
"""
import argparse, datetime, pathlib, platform, re, subprocess, sys

def command(args, timeout=20):
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return f'$ {" ".join(args)}\nexit={r.returncode}\n{r.stdout}\n{r.stderr}\n'
    except (OSError, subprocess.TimeoutExpired) as e:
        return f'$ {" ".join(args)}\nERROR: {e}\n'

def main():
    ap=argparse.ArgumentParser(description='Passive USB capability diagnostic for DDJ-1000SRT')
    ap.add_argument('--output', default='usb-diagnostic.txt')
    ap.add_argument('--capture-interface', help='Only if a real USB capture interface is listed by tcpdump -D')
    ap.add_argument('--seconds', type=int, default=20)
    args=ap.parse_args()
    if platform.system() != 'Darwin':
        print('Run this diagnostic on macOS.', file=sys.stderr); return 2
    if args.capture_interface:
        if not re.fullmatch(r'[A-Za-z0-9_.-]+', args.capture_interface):
            ap.error('Invalid interface name')
        pcap=pathlib.Path(args.output).with_suffix('.pcap')
        print('Capturing on explicitly selected interface; macOS may require sudo.')
        print(command(['tcpdump','-i',args.capture_interface,'-w',str(pcap),'-G',str(args.seconds),'-W','1'], timeout=args.seconds+10))
        print(f'Check capture file: {pcap}')
        return 0
    report = pathlib.Path(args.output).expanduser().resolve()
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text(f"DDJ USB diagnostic started {datetime.datetime.now().isoformat()}\n")
    print(f"Report created: {report}", flush=True)
    parts=[f'DDJ USB diagnostic {datetime.datetime.now().isoformat()}\n',
           'Read-only inventory; this does NOT capture USB payloads.\n',
           command(['sw_vers']),
           command(['system_profiler','SPUSBDataType'], 45),
           command(['ioreg','-p','IOUSB','-l','-w','0'], 30),
           command(['tcpdump','-D'], 15),
           '\nUSB payload capture is possible ONLY if a suitable USB capture interface/driver exists.\n'
           'Do not mistake en0/lo0 network packets for USB MIDI packets.\n'
           'If none exists, a hardware USB analyzer or specialized supported macOS capture mechanism is required.\n']
    report.write_text('\n'.join(parts))
    print('Saved', report)
    print('Search output for DDJ/Pioneer and examine tcpdump interfaces for actual USB capture support.')
    return 0
if __name__=='__main__': sys.exit(main())
