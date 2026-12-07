import socket, struct, sys
port=int(sys.argv[1]) if len(sys.argv)>1 else 2333
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
def q(b): return struct.pack(">I",len(b))+b
adif=b"<call:5>DL1UD <gridsquare:4>JO62 <mode:3>FT8 <rst_sent:3>-10 <rst_rcvd:3>-12 <qso_date:8>20261207 <time_on:6>191500 <band:3>20m <freq:9>14.074512 <eor>"
pkt=struct.pack(">III",0xADBCCBDA,2,12)+q(b"WSJT-X")+q(adif)
s.sendto(pkt,("127.0.0.1",port))
n1mm=b"""<?xml version="1.0" encoding="utf-8"?><contactinfo><app>N1MM</app><contestname>DX</contestname><timestamp>2026-12-07 19:20:05</timestamp><mycall>IU6CWS</mycall><band>7</band><rxfreq>702500</rxfreq><txfreq>702500</txfreq><operator></operator><mode>CW</mode><call>OK1N1M</call><snt>599</snt><rcv>579</rcv></contactinfo>"""
s.sendto(n1mm,("127.0.0.1",port))
s.sendto(b"<CALL:6>EA4LOG <QSO_DATE:8>20261207 <TIME_ON:4>1925 <BAND:3>40M <MODE:3>SSB <RST_SENT:2>59 <RST_RCVD:2>57 <EOR>",("127.0.0.1",port))
print("sent 3")
