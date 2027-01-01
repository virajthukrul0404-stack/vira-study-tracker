using System;
using System.Security.Cryptography;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
[assembly: AssemblyTitle("VIRA")]
[assembly: AssemblyProduct("VIRA")]
[assembly: AssemblyVersion("1.6.0.0")]
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

internal sealed class Bundle {
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool SetHandleInformation(IntPtr handle, uint mask, uint flags);
    readonly Dictionary<string,byte[]> files = new Dictionary<string,byte[]>(StringComparer.Ordinal);
    TcpListener listener;
    readonly Semaphore workers = new Semaphore(16,16);
    public string Origin { get; private set; }
    public Bundle() {
        using(var zip = new ZipArchive(Assembly.GetExecutingAssembly().GetManifestResourceStream("web.zip"))) {
            foreach(var entry in zip.Entries) {
                if(entry.FullName=="_headers") continue;
                using(var stream=entry.Open())
                using(var data=new MemoryStream()) {
                    stream.CopyTo(data);
                    files.Add("/"+entry.FullName,data.ToArray());
                }
            }
        }
        files.Add("/",files["/index.html"]);
    }
    static string Mime(string path) {
        switch(Path.GetExtension(path)) {
            case "": case ".html": return "text/html; charset=utf-8";
            case ".wasm": return "application/wasm";
            case ".js": return "application/javascript; charset=utf-8";
            case ".json": return "application/json";
            case ".png": return "image/png";
            case ".ttf": return "font/ttf";
            case ".otf": return "font/otf";
            default: return "application/octet-stream";
        }
    }
    public void Start(int port) {
        listener=new TcpListener(IPAddress.Loopback,port);
        listener.ExclusiveAddressUse=true;
        try {
            listener.Start();
            // Chrome may outlive the tray app. Only the launcher should hold
            // the listening socket when a new version takes over this port.
            if(!SetHandleInformation(listener.Server.Handle,1,0))
                throw new IOException("Unable to prepare the local app server.");
        }
        catch(SocketException e) {
            listener.Stop(); listener=null;
            if(port!=2037 || (e.SocketErrorCode!=SocketError.AddressAlreadyInUse && e.SocketErrorCode!=SocketError.AccessDenied)) throw;
            Origin="http://127.0.0.1:2037";
            // The older Windows launcher can already be serving this release.
            try {
                foreach(string path in new[]{"/","/offline.js","/google.js","/main.dart.js"}) {
                    var request=(HttpWebRequest)WebRequest.Create(Origin+path);
                    request.Proxy=null;
                    request.Timeout=3000;
                    request.ReadWriteTimeout=3000;
                    request.AllowAutoRedirect=false;
                    using(var response=(HttpWebResponse)request.GetResponse())
                    using(var s=response.GetResponseStream()) {
                        if(response.StatusCode!=HttpStatusCode.OK || response.ContentLength!=files[path].Length)
                            throw new InvalidDataException();
                        var bytes=new BinaryReader(s).ReadBytes(files[path].Length);
                        if(!bytes.SequenceEqual(files[path])) throw new InvalidDataException();
                    }
                }
                return;
            } catch(Exception) {
                throw new IOException("Port 2037 is in use by a different app or version. Close the old launcher and try again. Your library has not been changed.");
            }
        }
        Origin="http://127.0.0.1:"+((IPEndPoint)listener.LocalEndpoint).Port;
        var thread=new Thread(Accept);
        thread.IsBackground=true;
        thread.Start();
    }
    void Accept() {
        while(true) {
            workers.WaitOne();
            TcpClient client;
            try { client=listener.AcceptTcpClient(); }
            catch(SocketException) { workers.Release(); return; }
            ThreadPool.QueueUserWorkItem(delegate {
                try { using(client) Serve(client); }
                catch(IOException) {}
                catch(SocketException) {}
                catch(ArgumentException) {}
                finally { workers.Release(); }
            });
        }
    }
    // Two fixed, first-party public resources. Do not forward any credentials,
    // browser headers, client input, redirects or remote scripts to the page.
    static byte[] Calendar(bool github,string handle) {
        if(!System.Text.RegularExpressions.Regex.IsMatch(handle,@"^[a-zA-Z0-9_-]{1,64}$"))
            throw new InvalidDataException();
        var url=github ? "https://github.com/users/"+handle+"/contributions" : "https://leetcode.com/graphql/";
        var req=(HttpWebRequest)WebRequest.Create(url);
        req.AllowAutoRedirect=false;
        req.UserAgent="VIRA/1.6";
        req.Headers[HttpRequestHeader.AcceptLanguage]="en";
        req.Timeout=12000;
        req.ReadWriteTimeout=10000;
        req.UseDefaultCredentials=false;
        req.AutomaticDecompression=DecompressionMethods.GZip | DecompressionMethods.Deflate;
        if(!github){
            var year=DateTime.Now.Year;
            const string query="query Calendar($username: String!, $year: Int!, $previous: Int!) { matchedUser(username: $username) { username current: userCalendar(year: $year) { submissionCalendar } prior: userCalendar(year: $previous) { submissionCalendar } } }";
            var bytes=Encoding.UTF8.GetBytes("{\"query\":\""+query+"\",\"variables\":{\"username\":\""+handle+"\",\"year\":"+year+",\"previous\":"+(year-1)+"}}");
            req.Method="POST";
            req.ContentType="application/json";
            req.ContentLength=bytes.Length;
            using(var stream=req.GetRequestStream())stream.Write(bytes,0,bytes.Length);
        }
        using(var response=(HttpWebResponse)req.GetResponse()){
            if(response.StatusCode!=HttpStatusCode.OK)throw new IOException();
            using(var stream=response.GetResponseStream())
            using(var body=new MemoryStream()){
                var buf=new byte[8192];int n;
                while((n=stream.Read(buf,0,buf.Length))>0) {
                    if(body.Length+n>1000000)throw new IOException();
                    body.Write(buf,0,n);
                }
                return body.ToArray();
            }
        }
    }
    static byte[] Google(string origin,bool renew,string body) {
        var json=new System.Web.Script.Serialization.JavaScriptSerializer { MaxJsonLength=32768, RecursionLimit=5 };
        var input=json.Deserialize<Dictionary<string,string>>(body);
        var utf=Encoding.UTF8;
        const string scope="https://www.googleapis.com/auth/drive.appdata";
        var user=DataProtectionScope.CurrentUser;
        var config=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"VIRA-Study","google-v1.dpapi");
        var local=json.Deserialize<Dictionary<string,string>>(utf.GetString(ProtectedData.Unprotect(
            File.ReadAllBytes(config),utf.GetBytes("VIRA.Google.Client.v1"),user)));
        if(input["clientId"]!=local["id"] || String.IsNullOrWhiteSpace(input["value"])) throw new InvalidDataException();
        var salt=utf.GetBytes("VIRA.Drive.v1:"+origin+":"+local["id"]);
        string value=input["value"];
        if(renew)value=utf.GetString(ProtectedData.Unprotect(Convert.FromBase64String(value),salt,user));
        var fields=new Dictionary<string,string>{
            {"client_id",local["id"]},{"client_secret",local["secret"]},
            {"grant_type",renew?"refresh_token":"authorization_code"},
            {renew?"refresh_token":"code",value}
        };
        if(!renew) fields.Add("redirect_uri",origin);
        Dictionary<string,object> result;
#if TEST
        if(value!=(renew?"test-renewal":"test-code"))throw new InvalidDataException();
        result=new Dictionary<string,object>{{"access_token","test-access"},{"scope",scope}};
        if(!renew)result.Add("refresh_token","test-renewal");
#else
        var post=utf.GetBytes(String.Join("&",fields.Select(f=>f.Key+"="+Uri.EscapeDataString(f.Value))));
        var req=(HttpWebRequest)WebRequest.Create("https://oauth2.googleapis.com/token");
        req.Method="POST";
        req.ContentType="application/x-www-form-urlencoded";
        req.ContentLength=post.Length;
        req.AllowAutoRedirect=false;
        req.Timeout=15000;
        req.ReadWriteTimeout=15000;
        using(var stream=req.GetRequestStream())stream.Write(post,0,post.Length);
        using(var response=(HttpWebResponse)req.GetResponse()){
            if(response.StatusCode!=HttpStatusCode.OK)throw new IOException();
            using(var reader=new StreamReader(response.GetResponseStream()))
                result=json.Deserialize<Dictionary<string,object>>(reader.ReadToEnd());
        }
#endif
        if(result.ContainsKey("scope") && (string)result["scope"]!=scope)throw new InvalidDataException();
        string grant=renew?input["value"]:"";
        if(result.ContainsKey("refresh_token") && !String.IsNullOrEmpty((string)result["refresh_token"]))
            grant=Convert.ToBase64String(ProtectedData.Protect(utf.GetBytes((string)result["refresh_token"]),salt,user));
        return utf.GetBytes(json.Serialize(new {access=(string)result["access_token"],grant=grant}));
    }
    void Serve(TcpClient client) {
        client.ReceiveTimeout=4000; client.SendTimeout=8000;
        var stream=client.GetStream();
        var buf=new byte[16384]; int n=0;
        string header=null;
        while(n<buf.Length) {
            int count=stream.Read(buf,n,buf.Length-n);
            if(count==0)return;
            n+=count;
            var text=Encoding.ASCII.GetString(buf,0,n);
            int stop=text.IndexOf("\r\n\r\n",StringComparison.Ordinal);
            if(stop>=0){header=text.Substring(0,stop);break;}
        }
        if(header==null)return;
        var lines=header.Split(new[]{"\r\n"},StringSplitOptions.None);
        var request=lines[0].Split(' ');
        if(request.Length!=3)return;
        var hosts=lines.Skip(1).Where(h=>h.StartsWith("Host:",StringComparison.OrdinalIgnoreCase)).ToArray();
        var path=request[1].Split('?')[0];
        byte[] data=null;
        string status;
        if(hosts.Length!=1 || "http://"+hosts[0].Substring(5).Trim()!=Origin)status="403 Forbidden";
        else if(path=="/_google/connect" || path=="/_google/renew"){
            var origins=lines.Where(h=>h.StartsWith("Origin:",StringComparison.OrdinalIgnoreCase)).ToArray();
            var lengths=lines.Where(h=>h.StartsWith("Content-Length:",StringComparison.OrdinalIgnoreCase)).ToArray();
            int size;
            if(request[0]!="POST" || request[1]!=path || origins.Length!=1 || origins[0].Substring(7).Trim()!=Origin ||
               !lines.Any(h=>h.Equals("X-VIRA-Auth: 1",StringComparison.OrdinalIgnoreCase)) ||
               lines.Any(h=>h.StartsWith("Transfer-Encoding:",StringComparison.OrdinalIgnoreCase)) ||
               lengths.Length!=1 || !int.TryParse(lengths[0].Substring(15).Trim(),out size) || size<1 || size>12288)
                status="403 Forbidden";
            else try {
                int start=header.Length+4;
                if(start+size>buf.Length)throw new InvalidDataException();
                while(n<start+size){
                    int count=stream.Read(buf,n,start+size-n);
                    if(count==0)return;
                    n+=count;
                }
                data=Google(Origin,path=="/_google/renew",Encoding.UTF8.GetString(buf,start,size));
                status="200 OK";
            } catch(WebException ex){
                if(ex.Response!=null)ex.Response.Close();
                status="502 Bad Gateway";
            } catch(Exception){status="400 Bad Request";}
        }
        else if(request[0]!="GET" && request[0]!="HEAD")status="405 Method Not Allowed";
        else if(path=="/_calendar/github" || path=="/_calendar/leetcode"){
            if(request[0]!="GET" || request[1]!=path ||
               !lines.Any(h=>h.Equals("X-VIRA-Calendar: 1",StringComparison.OrdinalIgnoreCase)) ||
               lines.Any(h=>h.StartsWith("Origin:",StringComparison.OrdinalIgnoreCase) && h.Substring(7).Trim()!=Origin))
                status="403 Forbidden";
            else {
                try {var handle=lines.Single(h=>h.StartsWith("X-VIRA-Handle:",StringComparison.OrdinalIgnoreCase)).Substring(14).Trim();
                    data=Calendar(path=="/_calendar/github",handle);status="200 OK";}
                catch(WebException ex) {
                    using(var failed=ex.Response as HttpWebResponse)
                        status=failed!=null && (int)failed.StatusCode==429?"429 Too Many Requests":"502 Bad Gateway";
                }
                catch(Exception){status="502 Bad Gateway";}
            }
        }
        else if(!files.TryGetValue(path,out data))status="404 Not Found";
        else status="200 OK";
        string type=path.StartsWith("/_google/")?"application/json":data==null || path.StartsWith("/_calendar/")?"text/plain; charset=utf-8":Mime(path);
        byte[] response=Encoding.ASCII.GetBytes("HTTP/1.1 "+status+"\r\nContent-Type: "+type+
            "\r\nContent-Length: "+(data==null?0:data.Length)+
            "\r\nCache-Control: "+(path.StartsWith("/_google/")?"no-store":"no-cache")+"\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n");
        stream.Write(response,0,response.Length);
        if(data!=null && request[0]!="HEAD")stream.Write(data,0,data.Length);
    }
    public bool OwnsPort {get{return listener!=null;}}
}

internal static class Desktop {
    const string Name="VIRA";
    const string Profile="Default";
    static readonly Bundle site=new Bundle();
    static string chrome;
    static void CheckChrome(){
        chrome=new[]{Environment.SpecialFolder.ProgramFiles,Environment.SpecialFolder.LocalApplicationData,Environment.SpecialFolder.ProgramFilesX86}
            .Select(p=>Path.Combine(Environment.GetFolderPath(p),@"Google\Chrome\Application\chrome.exe")).FirstOrDefault(File.Exists);
        if(chrome==null)throw new FileNotFoundException("Chrome was not found. No software has been installed.");
        if(!Directory.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),@"Google\Chrome\User Data",Profile)))
            throw new DirectoryNotFoundException("Chrome's default profile folder was not found. Open that profile in Chrome, then try again.");
    }
    static IntPtr window=IntPtr.Zero;
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd,StringBuilder text,int size);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd,int command);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
    static bool IsApp(IntPtr hwnd){
        if(hwnd==IntPtr.Zero)return false;
        var title=new StringBuilder(128);
        GetWindowText(hwnd,title,title.Capacity);
        if(title.ToString()!=Name)return false;
        uint pid;GetWindowThreadProcessId(hwnd,out pid);
        try {using(var app=Process.GetProcessById((int)pid))return app.ProcessName=="chrome";}
        catch(ArgumentException){return false;}
    }
    static DateTime detect;
    static void Open(){
        if(IsApp(window)){
            if(IsIconic(window))ShowWindow(window,9);
            SetForegroundWindow(window); return;
        }
        detect=DateTime.UtcNow.AddSeconds(20);
        Process.Start(new ProcessStartInfo(chrome,"--profile-directory=\""+Profile+"\" --app="+site.Origin+"/?viraLaunch="+DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()){UseShellExecute=false});
    }
    [STAThread]
    static int Main(){
#if TEST
        CheckChrome();
        site.Start(0);
        Console.WriteLine(site.Origin);
        Console.ReadLine();
#else
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        try {
            bool first;
            using(var signal=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\ViraStudyLauncher_2037",out first)){
                if(!first){signal.Set();return 0;}
                CheckChrome();
                site.Start(2037);
                Open();
                if(!site.OwnsPort)return 0;
                using(var icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath))
                using(var tray=new NotifyIcon())
                using(var menu=new ContextMenuStrip())
                using(var timer=new System.Windows.Forms.Timer()){
                    menu.Items.Add("Open VIRA",null,delegate{Open();});
                    menu.Items.Add("Exit VIRA server",null,delegate{Application.Exit();});
                    tray.Icon=icon; tray.Text="VIRA | Local app"; tray.ContextMenuStrip=menu;
                    tray.DoubleClick+=delegate{Open();};
                    tray.Visible=true;
                    timer.Interval=350;
                    timer.Tick+=delegate{
                        if(signal.WaitOne(0))Open();
                        if(detect>DateTime.UtcNow){
                            IntPtr hwnd=GetForegroundWindow();
                            if(IsApp(hwnd)){window=hwnd;detect=DateTime.MinValue;}
                        }
                    };
                    timer.Start();
                    Application.Run();
                    tray.Visible=false;
                }
            }
        }catch(Exception e){
            MessageBox.Show(e.Message,Name,MessageBoxButtons.OK,MessageBoxIcon.Warning);
            return 1;
        }
#endif
        return 0;
    }
}
