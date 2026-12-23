using System.Diagnostics;
using System.Text;
using System.Text.Json;
using Style = IslandButton.Style;

internal static class Program {
    [STAThread] internal static int Main(string[] args) {
        ApplicationConfiguration.Initialize();
        if(args.FirstOrDefault()=="--apply")return Install.Apply(args);
        try { Island.Load(); }
        catch(Exception) {
            if(args.FirstOrDefault()!="--updated")
                MessageBox.Show("找不到界面文件，请完整解压转译助手后再打开。","AnimalDuo");
            return 1;
        }
        Application.Run(new Builder(args));
        return 0;
    }
}

internal sealed class Builder : Form {
    internal enum Page { Main, Files, Guide }
    private Page page;
    private readonly string[] launch;
    private readonly string tools=Path.Combine(AppContext.BaseDirectory,"tools");
    private readonly string[] selected=["","",""];
    private static readonly string[] names=["游戏文件夹","本机密钥","保存位置"];
    private static readonly string[] prompt=["选择游戏本体和 3.0.3 更新所在的文件夹","自动查找游戏文件夹中的 prod.keys","与游戏文件夹相同"];
    private static readonly string[] drawings=["folder","key","parcel"];
    private readonly IslandButton[] choose=new IslandButton[3], reset=new IslandButton[3];
    private readonly IslandButton drop=new(Style.Drop,"选择或拖入游戏文件夹");
    private readonly IslandButton files=new(Style.Link,"文件设置","settings"),check=new(Style.Link,"检查环境","search"),
        guide=new(Style.Link,"安装向导","tools"), make=new(Style.Build,"生成完整 IPA","plane"),
        back=new(Style.Check,"返回"), retry=new(Style.Build,"重新检查","plane"), show=new(Style.Check,"打开文件夹"),
        update=new(Style.Badge,"v"+Updates.Current), github=new(Style.Link,"GitHub","repository"),
        journal=new(Style.Link,"小红书","journal"), metalPath=new(Style.Pick,"选择位置"), cancel=new(Style.Check,"取消");
    private readonly IslandButton firstOpen=new(Style.Link,"首次打开指引","book");
    private readonly Func<string,bool> openDocument;
    private readonly Bitmap backdrop=Island.Background();
    private readonly ToolTip tooltip=new(){AutoPopDelay=12000,InitialDelay=450};
    private readonly Label accessibleStatus=new(){AccessibleRole=AccessibleRole.StatusBar,AutoSize=false,Size=new Size(1,1),BackColor=Island.Cream};
    private readonly System.Windows.Forms.Timer clock=new(){Interval=1000};
    private readonly Stopwatch elapsed=new();
    private CancellationTokenSource? request;
    private bool busy,failed,passed,committing;
    private string message="",step="",metal="",fontPath="";
    private string? result;
    private string[] guideNotes=["","",""];
    private int progress;
    internal bool Dragging {get;private set;}
    internal float ScaleFactor {get;private set;}=1;

    public Builder(string[] args, Func<string,bool>? openDocument=null) {
        this.openDocument=openDocument??OpenDocument;
        launch=args;
        Text=$"AnimalDuo 转译助手 {Updates.Current}   ·   Windows x64 预览版";
        BackColor=Island.Cream;
        FormBorderStyle=FormBorderStyle.FixedSingle;
        MaximizeBox=false;AllowDrop=true;AutoScaleMode=AutoScaleMode.None;
        StartPosition=FormStartPosition.CenterScreen;
        DoubleBuffered=true;KeyPreview=true;
        SetStyle(ControlStyles.ResizeRedraw|ControlStyles.OptimizedDoubleBuffer,true);
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        Controls.AddRange([drop,files,check,guide,make,show,update,github,journal,back,retry,metalPath,cancel,firstOpen,accessibleStatus]);
        for(int i=0;i<3;i++){
            var k=i;
            var pick=choose[i]=new IslandButton(Style.Pick,"选择");
            pick.Click+=(_,_)=>{if(page==Page.Files)Pick(k);else GuideAction(k);};
            var clear=reset[i]=new IslandButton(Style.Clear,"×");
            clear.Click+=(_,_)=>{if(page==Page.Files)SelectPath(k,"");else {if(k==1)metal="";else fontPath="";Navigate(Page.Guide);}};
            Controls.AddRange([pick,clear]);
        }
        foreach(Control c in Controls)c.TabIndex=Controls.GetChildIndex(c);
        update.AccessibleName="检查更新，当前版本 "+Updates.Current;
        tooltip.SetToolTip(firstOpen,"打开本机的首次打开指引  (F1)");
        firstOpen.AccessibleDescription="离线查看安装、验证和更新步骤，快捷键 F1";
        firstOpen.Click+=(_,_)=>ShowFirstOpen();
        tooltip.SetToolTip(update,"检查更新  (Ctrl+U)");
        tooltip.SetToolTip(metalPath,"选择包含 metal.exe 和 metallib.exe 的文件夹");
        drop.Click+=(_,_)=>Pick(0);
        files.Click+=(_,_)=>Navigate(Page.Files);
        guide.Click+=(_,_)=>Navigate(Page.Guide);
        back.Click+=(_,_)=>Navigate(Page.Main);
        metalPath.Click+=(_,_)=>ChooseMetal();
        github.Click+=(_,_)=>Open(Updates.Repository);
        journal.Click+=(_,_)=>Open("https://xhslink.com/o/3VwQf1aEJ3h");
        update.Click+=async (_,_)=>await CheckUpdate();
        cancel.Click+=(_,_)=>request?.Cancel();
        check.Click+=async (_,_)=>await Run(selected[0].Length==0?"verify-tool":"check");
        retry.Click+=async (_,_)=>{RefreshGuide();await Run("verify-tool");};
        make.Click+=async (_,_)=>{
            if(selected[0].Length==0 && !Pick(0,true))return;
            await Run("convert");
        };
        show.Click+=(_,_)=>{
            if(result==null||!File.Exists(result)){message="请检查 IPA 的保存位置。";RefreshStatus();return;}
            try {Process.Start(new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe")){
                UseShellExecute=false,Arguments="/select,\""+result+"\""});}
            catch {message="已保存到 "+Path.GetDirectoryName(result);RefreshStatus();}
        };
        KeyDown+=async (_,e)=>{
            if(e.KeyData==Keys.F1){e.SuppressKeyPress=true;firstOpen.PerformClick();return;}
            if(e.KeyData==(Keys.Control|Keys.U)){e.SuppressKeyPress=true;await CheckUpdate();}
            if(e.KeyCode==Keys.Escape && !busy && page!=Page.Main)Navigate(Page.Main);
        };
        DragEnter+=(_,e)=>{
            Dragging=!busy && page!=Page.Guide && e.Data?.GetData(DataFormats.FileDrop) is string[] {Length:1} f && Directory.Exists(f[0]);
            e.Effect=Dragging?DragDropEffects.Copy:DragDropEffects.None;drop.Invalidate();
        };
        DragLeave+=(_,_)=>{Dragging=false;drop.Invalidate();};
        DragDrop+=(_,e)=>{
            Dragging=false;drop.Invalidate();
            if(!busy && page!=Page.Guide && e.Data?.GetData(DataFormats.FileDrop) is string[] {Length:1} f && Directory.Exists(f[0]))
                SelectPath(0,f[0]);
        };
        FormClosing+=(_,e)=>{
            if(busy && e.CloseReason==CloseReason.UserClosing){
                e.Cancel=true;
                if(request!=null && !committing)request.Cancel();
                else if(request==null)MessageBox.Show(this,"正在处理本地文件。可以先最小化窗口，完成后再关闭。",Text);
            }
        };
        Activated+=(_,_)=>{if(!busy && page==Page.Guide){RefreshGuide();RefreshButtons();}};
        clock.Tick+=(_,_)=>RefreshStatus();
        DpiChanged+=(_,_)=>BeginInvoke(()=>FitScreen());
        FitScreen();
    }
    protected override void OnShown(EventArgs e){
        base.OnShown(e);FitScreen();
        if(launch.FirstOrDefault()=="--restored"){
            failed=true;message="新版启动失败，已恢复旧版。";RefreshStatus();
        }
        if(launch.FirstOrDefault()=="--updated"){
            message="已更新到 "+Updates.Current;passed=true;RefreshStatus();
            BeginInvoke(async ()=>{Refresh();await Install.Confirm(launch);});
        }
    }
    private static bool OpenDocument(string path) {
        try {
            if(!File.Exists(path))return false;
            Package.Regular(path);
            using var viewer=Process.Start(new ProcessStartInfo(path){UseShellExecute=true,Verb="open"});
            return true;
        }catch(Exception error) when(error is IOException or UnauthorizedAccessException or
            System.ComponentModel.Win32Exception or InvalidOperationException or InvalidDataException){
            return false;
        }
    }
    private void ShowFirstOpen() {
        if(busy)return;
        foreach(string name in new[]{"00-First-Open.pdf","README.txt"})
            if(openDocument(Path.Combine(AppContext.BaseDirectory,name)))return;
        MessageBox.Show(this,"请完整解压 ZIP，再打开文件夹里的 00-First-Open.pdf 或 README.txt。",
                        "首次打开指引",MessageBoxButtons.OK,MessageBoxIcon.Information);
    }
    private void Open(string address) {
        try {Process.Start(new ProcessStartInfo(address){UseShellExecute=true});}
        catch {MessageBox.Show(this,"请在浏览器中打开\n"+address,Text);}
    }
    internal void Navigate(Page value) {
        if(busy)return;
        page=value;message="";failed=passed=Dragging=false;
        if(page==Page.Guide)RefreshGuide();
        RefreshButtons();
    }
    private string Value(int i) {
        string name=Path.GetFileName(Path.TrimEndingDirectorySeparator(selected[i]));
        return selected[i].Length==0?prompt[i]:name.Length==0?selected[i]:name;
    }
    private void SelectPath(int k,string path) {
        selected[k]=path;result=null;progress=0;message="";failed=passed=false;
        RefreshButtons();
    }
    protected override void Dispose(bool disposing) {
        if(disposing){clock.Dispose();backdrop.Dispose();tooltip.Dispose();}
        base.Dispose(disposing);
    }
    private void FitScreen(){
        var screen=Screen.FromControl(this).WorkingArea;
        int frameWidth=Width-ClientSize.Width, frameHeight=Height-ClientSize.Height;
        ScaleFactor=Math.Min(DeviceDpi/96f,Math.Min((screen.Width-frameWidth-8)/704f,(screen.Height-frameHeight-8)/578f));
        ClientSize=new Size(Px(704),Px(578));
        Left=Math.Max(screen.Left,Math.Min(Left,screen.Right-Width));
        Top=Math.Max(screen.Top,Math.Min(Top,screen.Bottom-Height));
        RefreshButtons();
    }
    private int Px(int n)=>(int)Math.Round(n*ScaleFactor);
    private void MoveItem(Control c,int x,int y,int w,int h)=>c.SetBounds(Px(x),Px(y),Px(x+w)-Px(x),Px(y+h)-Px(y));
    private bool Pick(int k,bool build=false) {
        if(busy)return false;
        if(k==1){
            using var dialog=new OpenFileDialog{Title="选择自己的本机密钥文件",Filter="本机密钥 (*.keys)|*.keys|所有文件|*.*",CheckFileExists=true};
            if(selected[0].Length>0)dialog.InitialDirectory=selected[0];
            if(dialog.ShowDialog(this)!=DialogResult.OK)return false;
            SelectPath(k,dialog.FileName);
        }else{
            using var dialog=new FolderBrowserDialog{
                Description=build?"选择本体和更新所在的文件夹，确定后将生成完整 IPA":k==0?"选择本体和更新所在的文件夹":"选择 IPA 的保存位置",
                UseDescriptionForTitle=true,ShowNewFolderButton=k==2};
            if(dialog.ShowDialog(this)!=DialogResult.OK)return false;
            SelectPath(k,dialog.SelectedPath);
        }
        return true;
    }
    private void RefreshButtons() {
        SuspendLayout();
        bool main=page==Page.Main && !busy,guidePage=page==Page.Guide;
        void Place(IslandButton b,bool visible,int x,int y,int w,int h){
            b.Visible=visible;
            b.Enabled=!busy||b==cancel;
            if(visible)MoveItem(b,x,y,w,h);
        }
        Place(update,true,319,54,70,24);
        Place(firstOpen,true,275,502,154,36);
        Place(github,true,460,502,90,36);
        Place(journal,true,560,502,86,36);
        Place(drop,main,58,180,588,153);
        drop.Text=selected[0].Length==0?"选择或拖入游戏文件夹":Value(0);
        drop.AccessibleDescription=selected[0].Length==0?"请把游戏本体和 3.0.3 更新放在同一个文件夹里":"已选择游戏文件夹，点击或拖入可更换";
        tooltip.SetToolTip(drop,selected[0].Length==0?drop.AccessibleDescription:selected[0]);
        Place(files,main,125,344,136,36);
        Place(check,main,284,344,136,36);
        Place(guide,main,443,344,136,36);
        Place(show,main&&result!=null,58,393,202,50);
        make.Text=result==null?"生成完整 IPA":"重新生成 IPA";
        Place(make,main,result==null?58:276,393,result==null?588:370,50);
        Place(back,!busy&&!main,58,393,guidePage?204:588,50);
        back.Text=guidePage?"返回":"完成";
        Place(retry,!busy&&guidePage,276,393,370,50);
        Place(metalPath,!busy&&guidePage,432,258,100,36);
        Place(cancel,busy&&request!=null&&!committing,296,391,112,40);
        for(int i=0;i<3;i++) {
            bool set=guidePage?i==1?metal.Length>0:i==2&&fontPath.Length>0:selected[i].Length>0;
            var b=choose[i];
            b.Text=guidePage?i switch {0=>"下载助手",1=>"获取工具",_=>"选择字体"}:set?"更换":"选择";
            b.AccessibleName=guidePage?b.Text:b.Text+names[i];
            b.AccessibleDescription=guidePage?guideNotes[i]:Value(i);
            tooltip.SetToolTip(b,b.AccessibleDescription);
            Place(b,!busy&&!main,542,188+i*70,104,36);
            var clear=reset[i];
            clear.AccessibleName="恢复默认"+(guidePage?i==1?"编译器":"字体":names[i]);
            tooltip.SetToolTip(clear,clear.AccessibleName);
            Place(clear,!busy&&!main&&set,guidePage&&i==1?394:504,191+i*70,30,30);
        }
        MoveItem(accessibleStatus,355,168,1,1);
        AcceptButton=busy?null:main?make:guidePage?retry:back;
        ResumeLayout();RefreshStatus();Invalidate();
    }

    private string Feedback=>message.Length>0?message:page switch {
        Page.Guide=>"指定位置仅本次有效，安装后点「重新检查」试编译。",
        Page.Files=>"密钥和输出可留空，请将个人文件保存在助手目录外。",
        _=>"预留 32 GiB 空间   ·   IPA 需要签名后安装"
    };
    private void RefreshStatus(){
        accessibleStatus.Text=accessibleStatus.AccessibleName=Feedback;
        Invalidate(new Rectangle(Px(53),Px(busy?176:445),Px(598),Px(busy?318:50)));
    }
    protected override void OnPaint(PaintEventArgs e){
        base.OnPaint(e);
        var g=e.Graphics;
        Island.Configure(g,ScaleFactor,ScaleFactor);
        g.DrawImage(backdrop,new RectangleF(0,0,704,578));
        Island.Fill(g,"23766666",42,99,296,40);
        Island.Fill(g,"fff9e9",42,96,296,40);
        Island.Fill(g,"226e5e",46,100,142,32);
        Island.Text(g,"iPhone / iPad",new(46,100,142,32),14,Color.White,true,true);
        Island.Text(g,"Windows x64",new(189,100,143,32),14,Island.Cocoa,true,true);
        if(busy) {
            Island.Draw(g,"parcel",323,196);
            Island.Text(g,step,new(65,259,574,32),19,Island.Cocoa,true,true);
            Island.Text(g,Feedback,new(68,296,568,44),14,Island.Muted,false,true,true);
            Island.Fill(g,"d6ead9",98,345,508,11);
            if(progress>0)Island.Fill(g,"36b099",98,345,508*progress/100f,11);
            Island.Text(g,$"{progress}%    ·    {elapsed.Elapsed:hh\\:mm\\:ss}",new(60,358,584,28),14,Island.Teal,true,true);
        } else if(page==Page.Main){
            Island.Fill(g,"e6decb",272,355,1,14);
            Island.Fill(g,"e6decb",431,355,1,14);
        } else {
            for(int i=0;i<3;i++) {
                int y=171+i*70;
                bool setup=page==Page.Guide;
                Island.Draw(g,setup?i switch{0=>"parcel",1=>"folder",_=>"key"}:drawings[i],58,y+6);
                string label=setup?i switch{0=>"内置组件",1=>"Metal 开发工具",_=>"本机字体"}:names[i];
                Island.Text(g,label,new(132,y+8,250,26),17,Island.Cocoa);
                Island.Text(g,setup?guideNotes[i]:Value(i),new(132,y+36,setup&&i==1?256:362,23),13,Island.Muted,false);
                if(i!=2)Island.Fill(g,"eee7cf",130,y+69,510,1);
            }
        }
        if(!busy)Island.Text(g,Feedback,new(58,445,588,48),13,failed?Island.Rust:passed?Island.Moss:Island.Muted,true,true,true);
        Island.Fill(g,"e9dfc5",58,496,588,1);
        var saved=g.Save();g.TranslateTransform(61,508);g.ScaleTransform(.82f,.82f);Island.Draw(g,"signature",0,0);g.Restore(saved);
        Island.Text(g,"by Poshanka",new(94,502,170,36),14,Island.Muted);
    }

    private static bool HasMetal(string? p)=>!string.IsNullOrWhiteSpace(p) && Path.IsPathFullyQualified(p)
        && File.Exists(Path.Combine(p,"metal.exe")) && File.Exists(Path.Combine(p,"metallib.exe"));
    private string FindMetal(){
        if(metal.Length>0)return metal;
        var paths=new List<string>();
        if(Environment.GetEnvironmentVariable("ANIMALDUO_METAL_BIN") is string home)paths.Add(home);
        foreach(string root in new[]{"ProgramFiles","ProgramFiles(x86)"}) {
            if(Environment.GetEnvironmentVariable(root) is not string dir)continue;
            try {
                foreach(string p in Directory.GetDirectories(dir,"Metal Developer Tools*").OrderDescending())
                    paths.AddRange([Path.Combine(p,"bin"),Path.Combine(p,"metal","bin"),p]);
            } catch(IOException){} catch(UnauthorizedAccessException){}
        }
        paths.AddRange((Environment.GetEnvironmentVariable("PATH")??"").Split(';'));
        return paths.FirstOrDefault(HasMetal)??"";
    }

    private void RefreshGuide(){
        bool runtime=new[]{"python/python.exe","dotnet/dotnet.exe","bin/spirv-cross.exe","reader/nx_extract.exe",
                            "engine.zip","blank-host.zip"}.All(n=>File.Exists(Path.Combine(tools,n)));
        string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"Fonts");
        string? font=fontPath.Length>0?fontPath:Environment.GetEnvironmentVariable("ANIMALDUO_FONT");
        font??=new[]{"ARIALUNI.TTF","msyh.ttc","msyh.ttf","simhei.ttf","meiryo.ttc","malgun.ttf","arial.ttf"}
            .Select(n=>Path.Combine(folder,n)).FirstOrDefault(File.Exists);
        guideNotes=[
            runtime?"已找到 Python、.NET 和图形工具":"组件缺失，请重新下载并完整解压",
            HasMetal(FindMetal())?"已找到编译器，点下方按钮试编译":"请安装 Apple 的 Windows 版工具",
            File.Exists(font)?"已找到 "+Path.GetFileName(font):"请选择可用的 TTF 或 TTC 字体"
        ];
    }

    private void GuideAction(int i){
        if(i==0){ Open(Updates.Latest);return; }
        if(i==1){ Open("https://developer.apple.com/metal/tools/");return; }
        using var dialog=new OpenFileDialog{Title="选择本机字体",Filter="标准字体|*.ttf;*.ttc",CheckFileExists=true};
        if(dialog.ShowDialog(this)==DialogResult.OK){fontPath=dialog.FileName;Navigate(Page.Guide);}
    }
    private void ChooseMetal(){
        using var dialog=new FolderBrowserDialog{Description="选择包含 metal.exe 和 metallib.exe 的目录",UseDescriptionForTitle=true,ShowNewFolderButton=false};
        if(dialog.ShowDialog(this)!=DialogResult.OK)return;
        var dir=dialog.SelectedPath;
        var found=new[]{dir,Path.Combine(dir,"bin"),Path.Combine(dir,"metal","bin")}.FirstOrDefault(HasMetal);
        if(found==null){message="未找到 metal.exe 和 metallib.exe，请选择工具的 bin 文件夹。";failed=true;RefreshStatus();return;}
        metal=found;Navigate(Page.Guide);
    }
    private void Begin(string title,string detail){
        busy=true;failed=passed=false;progress=0;step=title;message=detail;
        elapsed.Restart();clock.Start();RefreshButtons();
    }
    private void Finish(bool error) {
        clock.Stop();elapsed.Stop();busy=false;failed=error;passed=!error;RefreshButtons();
    }
    private async Task CheckUpdate() {
        if(busy)return;
        using var cancelSource=new CancellationTokenSource();
        request=cancelSource;
        var token=request.Token;
        Begin("检查更新","正在查询 GitHub 正式版…");
        bool error=false,exit=false;
        try {
            var version=await Updates.LatestWindows(token);
            token.ThrowIfCancellationRequested();
            if(version==null){message="当前没有更高版本的 Windows 转译助手。";return;}
            var answer=MessageBox.Show(this,$"发现 Windows 转译助手 {version}。\n下载并验证后将关闭并重启助手。请将个人文件放在助手目录外。\n\n现在下载并更新吗？",
                                       "AnimalDuo 更新",MessageBoxButtons.YesNo,MessageBoxIcon.Information);
            if(answer!=DialogResult.Yes){message="已保留当前版本。";return;}
            step="更新到 "+version;message="正在下载 Windows 更新包…";RefreshStatus();
            var report=new Progress<int>(n=>{
                if(request!=cancelSource)return;
                progress=n;
                if(n>=96){committing=true;message="正在准备重新打开助手…";RefreshButtons();}
                else if(n>=91)message="正在检查安装目录并准备替换…";
                else if(n>=86)message="正在验证签名和文件完整性…";
                RefreshStatus();
            });
            await Install.Prepare(version,report,token);
            exit=true;
        } catch(OperationCanceledException) when(token.IsCancellationRequested) {
            message="已取消更新。";
        } catch(Exception) {
            error=true;
            message="更新未完成，已保留当前版本。";
            if(MessageBox.Show(this,"请检查网络和磁盘空间，确保助手目录可写且没有额外文件。签名或文件校验失败时不会覆盖当前版本。\n\n打开 GitHub 发布页手动下载吗？",
                               "无法更新",MessageBoxButtons.YesNo,MessageBoxIcon.Warning)==DialogResult.Yes)Open(Updates.Latest);
        } finally {
            request=null;committing=false;Finish(error);
            if(exit)Close();
        }
    }
    private async Task Run(string action) {
        if(busy)return;
        bool converting=action=="convert";
        if(converting)result=null;
        Begin(converting?"生成完整 IPA":"检查环境","正在检查本机环境…");
        bool error=false,finished=false;

        try {
            string output=selected[2].Length>0?selected[2]:selected[0].Length>0?selected[0]:Path.GetTempPath();
            var start=new ProcessStartInfo(Path.Combine(tools,"python","python.exe")) {
                UseShellExecute=false,WorkingDirectory=tools,CreateNoWindow=true,RedirectStandardOutput=true,
                RedirectStandardError=true,StandardOutputEncoding=Encoding.UTF8,StandardErrorEncoding=Encoding.UTF8
            };
            foreach(string x in new[]{"-I","-B","-X","utf8",Path.Combine(tools,"convert.py"),action,"--output",output})start.ArgumentList.Add(x);
            if(action!="verify-tool") {
                start.ArgumentList.Add("--input");start.ArgumentList.Add(selected[0]);
                if(selected[1].Length>0){start.ArgumentList.Add("--keys");start.ArgumentList.Add(selected[1]);}
            }
            var compiler=FindMetal();
            if(HasMetal(compiler))start.Environment["ANIMALDUO_METAL_BIN"]=compiler;
            if(fontPath.Length>0)start.Environment["ANIMALDUO_FONT"]=fontPath;
            using var process=Process.Start(start) ?? throw new IOException();
            var drain=process.StandardError.BaseStream.CopyToAsync(Stream.Null);
            while(await process.StandardOutput.ReadLineAsync() is string line) {
                try {
                    using var data=JsonDocument.Parse(line);
                    var obj=data.RootElement;
                    if(!obj.TryGetProperty("stage",out var st))continue;
                    var phase=st.GetString();
                    if(obj.TryGetProperty("message",out var label))message=label.GetString()??"";
                    if(obj.TryGetProperty("percent",out var n))progress=Math.Clamp(n.GetInt32(),progress,100);
                    if(phase=="failed")error=true;
                    RefreshStatus();
                    if(phase=="done") {result=obj.GetProperty("file").GetString();finished=File.Exists(result);}
                    if(phase=="checked" && action!="convert")finished=true;
                } catch(JsonException) {}
            }
            await process.WaitForExitAsync();
            await drain;
            if(process.ExitCode!=0||!finished) {
                if(!error)message="未能完成操作。请完整解压工具，并检查磁盘空间和依赖。";
                error=true;
            }
            if(!error)progress=100;
        } catch(Exception) {
            message="无法启动本机工具。请先完整解压压缩包，并检查读写权限。";error=true;
        } finally {
            if(error && converting)result=null;
            if(page==Page.Guide)RefreshGuide();
            Finish(error);
        }
    }
}
