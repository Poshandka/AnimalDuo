using System.Diagnostics;
using System.Drawing;
using System.Text;
using System.Text.Json;
using System.Windows.Forms;

internal static class Program {
    [STAThread] private static void Main() {
        ApplicationConfiguration.Initialize();
        try { Island.Load(); }
        catch(Exception) { MessageBox.Show("找不到界面文件，请完整解压转译助手后再打开。","AnimalDuo");return; }
        Application.Run(new Builder());
    }
}

internal sealed class Builder : Form {
    private readonly string tools=Path.Combine(AppContext.BaseDirectory,"tools");
    private readonly string[] selected=["","",""];
    private static readonly string[] names=["游戏文件夹","本机密钥","保存位置"];
    private static readonly string[] prompt=["拖入本体和 3.0.3 更新所在的文件夹","自动查找游戏文件夹中的 prod.keys","与游戏文件夹相同"];
    private static readonly string[] drawings=["folder","key","parcel"];
    private readonly IslandButton[] choose=new IslandButton[3];
    private readonly IslandButton?[] reset=new IslandButton?[3];
    private readonly IslandButton show=new(IslandButton.Style.Check,"打开文件夹","ok");
    private readonly IslandButton check=new(IslandButton.Style.Check,"检查环境","glass");
    private readonly IslandButton make=new(IslandButton.Style.Build,"生成完整 IPA","plane");
    private readonly Bitmap backdrop=Island.Background();
    private readonly ToolTip tooltip=new(){ AutoPopDelay=12000,InitialDelay=450 };
    private readonly Label accessibleStatus=new(){AccessibleRole=AccessibleRole.StatusBar,AutoSize=false,Size=new Size(1,1),BackColor=Island.Cream};
    private bool busy,checking,drop,failed,passed;
    private string message="";
    private string? result;
    private int progress;
    private int hoverRow=-1;
    internal float ScaleFactor {get;private set;}=1;

    public Builder() {
        Text="AnimalDuo 转译助手 1.4.2   ·   Windows 预览版";
        BackColor=Island.Cream;
        FormBorderStyle=FormBorderStyle.FixedSingle;
        MaximizeBox=false;AllowDrop=true;AutoScaleMode=AutoScaleMode.None;
        StartPosition=FormStartPosition.CenterScreen;
        DoubleBuffered=true;
        SetStyle(ControlStyles.ResizeRedraw|ControlStyles.OptimizedDoubleBuffer,true);
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        for(int i=0;i<3;i++){
            var k=i;
            var pick=choose[i]=new IslandButton(IslandButton.Style.Pick,"选择","chevron"){TabIndex=2*i};
            pick.Click+=(_,_)=>Pick(k);
            Controls.Add(pick);
            if(i!=0){
                var clear=reset[i]=new IslandButton(IslandButton.Style.Clear,"×"){TabIndex=2*i+1,AccessibleName="恢复默认"+names[i]};
                clear.Click+=(_,_)=>SelectPath(k,"");
                tooltip.SetToolTip(clear,"恢复默认"+names[i]);
                Controls.Add(clear);
            }
        }
        check.TabIndex=6; show.TabIndex=7;make.TabIndex=8;
        Controls.AddRange([check,show,make,accessibleStatus]);
        check.Click+=async (_,_)=>await Run(selected[0].Length==0?"verify-tool":"check");
        make.Click+=async (_,_)=>{
            if(selected[0].Length==0 && !Pick(0,true))return;
            await Run("convert");
        };
        AcceptButton=make;
        show.Click+=(_,_)=>{
            if(result!=null && File.Exists(result)){
                try {Process.Start(new ProcessStartInfo("explorer.exe"){UseShellExecute=false,Arguments="/select,\""+result+"\""});}
                catch {message="已保存到 "+Path.GetDirectoryName(result);RefreshStatus();}
            }
        };
        DragEnter+=(_,e)=>{
            drop=!busy && e.Data?.GetData(DataFormats.FileDrop) is string[] {Length:1} files && Directory.Exists(files[0]);
            e.Effect=drop ? DragDropEffects.Copy : DragDropEffects.None;Invalidate();
        };
        DragLeave+=(_,_)=>{drop=false;Invalidate();};
        DragDrop+=(_,e)=>{
            drop=false;
            if(!busy && e.Data?.GetData(DataFormats.FileDrop) is string[] {Length:1} files && Directory.Exists(files[0]))
                SelectPath(0,files[0]);
            Invalidate();
        };
        FormClosing+=(_,e)=>{
            if(busy && e.CloseReason==CloseReason.UserClosing){
                e.Cancel=true; MessageBox.Show(this,"正在处理本地文件。可以先最小化窗口，完成后再关闭。",Text);
            }
        };
        FitScreen();
        DpiChanged+=(_,e)=>BeginInvoke(()=>FitScreen());
    }
    protected override void OnShown(EventArgs e){base.OnShown(e);FitScreen();}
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
    private void RefreshButtons(){
        SuspendLayout();
        for(int i=0;i<3;i++){
            bool set=selected[i].Length>0;
            var p=choose[i];p.Enabled=!busy;p.Text=set?"更换":"选择";
            p.AccessibleName=p.Text+names[i];p.AccessibleDescription=set?Value(i):prompt[i];
            MoveItem(p,548,189+71*i,98,38);
            if(reset[i] is IslandButton clear){clear.Visible=set;clear.Enabled=!busy;MoveItem(clear,507,194+71*i,26,28);}
        }
        show.Visible=result!=null; make.Enabled=check.Enabled=show.Enabled=!busy;
        check.Text=busy&&checking?"检查中…":"检查环境";
        make.Text=busy&&!checking?"正在生成…":result!=null?"重新生成":"生成完整 IPA";
        MoveItem(check,58,467,result!=null?166:202,56);
        MoveItem(show,240,467,177,56);
        MoveItem(make,result!=null?433:276,467,result!=null?213:370,56);
        MoveItem(accessibleStatus,355,165,1,1);
        ResumeLayout();
        RefreshStatus();Invalidate();
    }
    private string Value(int i){
        if(i==0 && drop)return "松开即可导入文件夹";
        string name=Path.GetFileName(Path.TrimEndingDirectorySeparator(selected[i]));
        return selected[i].Length==0?prompt[i]:(name.Length==0?selected[i]:name);
    }
    private string Feedback =>message.Length==0?"请预留至少 32 GiB 空间，生成的 IPA 需要签名后安装。":message;
    private void RefreshStatus(){
        accessibleStatus.Text=Feedback;
        accessibleStatus.AccessibleName=Feedback;
        Invalidate(new Rectangle(Px(56),Px(392),Px(592),Px(60)));
    }
    protected override void OnPaint(PaintEventArgs e){
        base.OnPaint(e);
        var g=e.Graphics;
        Island.Configure(g,ScaleFactor,ScaleFactor);
        g.DrawImage(backdrop,new RectangleF(0,0,704,578));
        Island.Text(g,"转译助手",new(47,98,98,30),14,Island.Cocoa,true,true);
        Island.Text(g,"iPhone / iPad",new(145,98,118,30),14,Island.Cocoa,true,true);
        Island.Text(g,"v1.4.2",new(263,98,69,30),14,Island.Cocoa,true,true);
        for(int i=0;i<3;i++){
            int y=172+i*71;
            if(i==0 && drop){
                Island.Fill(g,"eff4ce",44,y+2,616,66,27);
                using var ring=Island.Pill(44,y+2,616,66,27);
                using var outline=new Pen(Island.Teal,2){DashPattern=[2.5f,2.5f]};
                g.DrawPath(outline,ring);
            }
            Island.Draw(g,drawings[i],58,y+6);
            Island.Text(g,names[i],new(132,y+8,350,26),18,Island.Cocoa);
            bool set=selected[i].Length>0;
            Island.Text(g,Value(i),new(132,y+36,(i>0&&set)?362:402,23),14,(set||i==0&&drop)?Island.Teal:Island.Muted,set);
        }
        bool green=passed||busy;
        Island.Fill(g,failed?"ffe7db":green?"e4f4dc":"f7efd4",58,394,588,56,22);
        Island.Draw(g,failed?"warning":busy?"shoot":passed?"ok":"note",73,busy?402:409);
        Island.Text(g,Feedback,new(108,busy?395:398,busy?453:523,busy?40:48),14,failed?Island.Rust:green?Island.Moss:Island.Cocoa,true,false,true);
        if(busy){
            Island.Text(g,progress+"%",new(563,396,72,39),15,Island.Teal,true,true);
            Island.Fill(g,"c4e3c7",78,434,548,7);
            Island.Fill(g,"38b092",78,434,Math.Max(6f,548*progress/100f),7);
        }
    }
    private int Row(Point p){
        if(busy || p.X<Px(58) || p.X>=Px(548)||p.Y<Px(172)||p.Y>=Px(385))return -1;
        return Math.Min(2,(int)((p.Y/ScaleFactor-172)/71));
    }
    protected override void OnMouseMove(MouseEventArgs e){
        base.OnMouseMove(e);
        int k=Row(e.Location);
        if(k<0 && e.Y>=Px(394)&&e.Y<Px(450))k=3;
        if(k==hoverRow)return;
        hoverRow=k; Cursor=k>=0&&k<3?Cursors.Hand:Cursors.Default;
        tooltip.SetToolTip(this,k<0?null:k==3?Feedback:k==1||selected[k].Length==0?Value(k):selected[k]);
    }
    protected override void OnMouseClick(MouseEventArgs e){
        base.OnMouseClick(e);int k=Row(e.Location);if(k>=0 && e.Button==MouseButtons.Left)Pick(k);
    }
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
    private void SelectPath(int k,string path) {
        selected[k]=path;result=null;progress=0;message="";failed=passed=false;hoverRow=-1;
        RefreshButtons();
    }
    protected override void Dispose(bool disposing) {
        if(disposing){backdrop.Dispose();tooltip.Dispose();}
        base.Dispose(disposing);
    }
    private async Task Run(string action) {
        if(busy)return;
        busy=true;result=null;failed=passed=false;checking=action!="convert";progress=0;
        message="正在检查本机环境…";RefreshButtons();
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
            busy=false;failed=error;passed=!error;
            if(error)result=null;
            RefreshButtons();
        }
    }
}
