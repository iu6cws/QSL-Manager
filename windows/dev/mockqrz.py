import http.server, urllib.parse, random, sys
random.seed(3)
calls=["SP1F","DK9BM","G1TPL","SN5MV","EA1AA","JA1ABC","K1ABC","VK2XYZ","UA3AAA","F4ABC","I2XYZ","OH1AB"]
names=["Zibi Kaźmierczak","Michael Müller","Pedro Luís","Darek Rasiński","José García","Taro Yamada","John Smith","Bruce Lee","Иван Петров","Jérôme Dupont","Luca Rossi","Mikko Häkkinen"]
recs=[]
for i in range(1,1137):
    c=random.randrange(len(calls))
    d=f"2026{random.randint(1,12):02d}{random.randint(1,28):02d}" if i<1130 else "20261204"
    f={"call":calls[c]+("" if i%17 else "/P"),"qso_date":d,"time_on":f"{random.randint(0,23):02d}{random.randint(0,59):02d}","band":random.choice(["40m","20m","15m","10m","80m"]),
       "freq":"7.076","mode":random.choice(["FT8","SSB","CW","MFSK"]),"rst_sent":"59","rst_rcvd":random.choice(["57","59","-09","-12"]),"name":names[c],"app_qrzlog_logid":str(1000+i*3)}
    if f["mode"]=="MFSK": f["submode"]="FT4"
    if i%5==0: f["app_qrzlog_status"]="C"
    if i%50==0: f["qsl_sent"]="Y"
    recs.append(f)
def adif(r): return "".join(f"<{k}:{len(v.encode())}>{v} " for k,v in r.items())+"<eor>\n"
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_POST(self):
        q=urllib.parse.parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode())
        a=q.get("ACTION",[""])[0]
        if q.get("KEY",[""])[0]!="GOOD": out="RESULT=AUTH&REASON=invalid api key"
        elif a=="STATUS": out="RESULT=OK&DATA="+urllib.parse.quote("BOOKID=1&CALLSIGN=IU6CWS&COUNT=%d"%len(recs))
        elif a=="FETCH":
            opt=dict(x.split(":") for x in q["OPTION"][0].split(","))
            after=int(opt["AFTERLOGID"]); mx=int(opt["MAX"])
            sel=[r for r in recs if int(r["app_qrzlog_logid"])>=after][:mx]
            if not sel: out="RESULT=FAIL&REASON=no log entries found&COUNT=0"
            else:
                body="".join(adif(r) for r in sel).replace("<","&lt;").replace(">","&gt;")
                out="RESULT=OK&COUNT=%d&ADIF=%s"%(len(sel),body)
        elif a=="INSERT": out="RESULT=REPLACE&LOGID=1"
        else: out="RESULT=FAIL"
        self.send_response(200); self.end_headers(); self.wfile.write(out.encode())
    def do_GET(self):
        u=urllib.parse.urlparse(self.path)
        if u.path.endswith("lotwreport.adi"):
            q=urllib.parse.parse_qs(u.query)
            if q.get("password",[""])[0]!="lotwpw": out="<html><body><b>Username/password incorrect</b></body></html>"
            else:
                out="ARRL Logbook of the World\n<PROGRAMID:4>LoTW\n<APP_LoTW_NUMREC:1>5\n<eoh>\n"
                for r in recs[:3]:  # same QSOs as QRZ, time shifted by 1 minute, confirmed
                    t=r["time_on"]; m=int(t[:2])*60+int(t[2:4])+1; t2="%02d%02d00"%((m//60)%24,m%60)
                    out+=adif({"call":r["call"],"band":r["band"].upper(),"mode":r["mode"],"qso_date":r["qso_date"],"time_on":t2,"qsl_rcvd":"Y","station_callsign":"IU6CWS"})
                out+=adif({"call":"ZL1ABC","band":"20M","mode":"FT8","qso_date":"20261206","time_on":"101500","qsl_rcvd":"N"})
                out+=adif({"call":"W6XYZ","band":"40M","mode":"CW","qso_date":"20261206","time_on":"221000","qsl_rcvd":"Y"})
                out+="<APP_LoTW_EOF>\n"
            self.send_response(200); self.end_headers(); self.wfile.write(out.encode()); return
        if u.path.endswith("DownloadInBox.cfm"):
            q=urllib.parse.parse_qs(u.query)
            if q.get("Password",[""])[0]!="eqslpw": out="<HTML>Error: No such Username/Password found</HTML>"
            else: out='<HTML>Your ADIF log file has been built. <A HREF="downloadedfiles/MOCK123.adi">.ADI file</A></HTML>'
            self.send_response(200); self.end_headers(); self.wfile.write(out.encode()); return
        if u.path.endswith("MOCK123.adi"):
            out="Received eQSLs\n<eoh>\n"
            r=recs[5]
            out+=adif({"call":r["call"],"qso_date":r["qso_date"],"time_on":r["time_on"],"band":r["band"],"mode":r["mode"],"rst_sent":"55","qsl_sent":"Y","qsl_sent_via":"E"})
            out+=adif({"call":"JA9EQS","qso_date":"20261207","time_on":"0640","band":"15m","mode":"SSB","rst_sent":"57","qsl_sent":"Y"})
            self.send_response(200); self.end_headers(); self.wfile.write(out.encode()); return
        q=urllib.parse.parse_qs(u.query.replace(";","&"))
        if "username" in q: x="<QRZDatabase><Session><Key>SESS</Key></Session></QRZDatabase>"
        else:
            c=q["callsign"][0]
            if c in ("SP1F","DK9BM","EA1AA","K1ABC"): x=f"<QRZDatabase><Callsign><call>{c}</call><fname>Op</fname><name>{c}</name><email>{c.lower()}@example.com</email></Callsign><Session><Key>SESS</Key></Session></QRZDatabase>"
            else: x=f"<QRZDatabase><Session><Error>Not found: {c}</Error><Key>SESS</Key></Session></QRZDatabase>"
        self.send_response(200); self.end_headers(); self.wfile.write(x.encode())
http.server.ThreadingHTTPServer(("127.0.0.1",8799),H).serve_forever()
