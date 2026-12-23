using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Globalization;
using System.Text.Json;

internal static class Island {
    private sealed record Paint(string c,float w,float[] p);
    private static Dictionary<string, Paint[]>? scenes;
    internal static void Load() {
        var path=Path.Combine(AppContext.BaseDirectory,"Island","theme.json");
        scenes=JsonSerializer.Deserialize<Dictionary<string,Paint[]>>(File.ReadAllBytes(path))
            ?? throw new InvalidDataException();
        foreach (string key in new[]{"macBackdrop","signature","journal","repository","folder","key","parcel","shoot","glass","plane","chevron","warning","ok","note"})
            if(!scenes.ContainsKey(key)) throw new InvalidDataException();
    }
    public static Color Ink(string value) {
        uint rgba=uint.Parse(value,NumberStyles.HexNumber,CultureInfo.InvariantCulture);
        uint argb=value.Length==8 ? rgba>>8 | rgba<<24 : 0xff000000|rgba;
        return Color.FromArgb(unchecked((int)argb));
    }
    public static readonly Color Cream=Ink("fff9e9"), Cocoa=Ink("634b36"), Teal=Ink("226e5e"),
        Muted=Ink("806e57"), Moss=Ink("277458"), Rust=Ink("a63e2b");
    public static void Configure(Graphics g, float sx,float sy) {
        g.SmoothingMode=SmoothingMode.AntiAlias;
        g.PixelOffsetMode=PixelOffsetMode.HighQuality;
        g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;
        g.InterpolationMode=InterpolationMode.HighQualityBicubic;
        g.ScaleTransform(sx,sy);
    }
    public static void Draw(Graphics g,string tag,float x,float y) {
        var state=g.Save();
        g.TranslateTransform(x,y);
        foreach(var cmd in scenes![tag]) {
            using var path=new GraphicsPath(FillMode.Winding);
            float[] v=cmd.p;
            PointF here=default;
            int i=0;
            PointF Next()=>new(v[i++],v[i++]);
            while(i<v.Length) {
                switch((int)v[i++]) {
                    case 0:path.StartFigure();here=Next();break;
                    case 1:var next=Next();path.AddLine(here,next);here=next;break;
                    case 2:var a=Next();var b=Next();var end=Next();path.AddBezier(here,a,b,end);here=end;break;
                    case 3:path.CloseFigure();break;
                    default:throw new InvalidDataException("Invalid drawing command");
                }
            }
            if(cmd.w>0) {
                using var p=new Pen(Ink(cmd.c),cmd.w){StartCap=LineCap.Round,EndCap=LineCap.Round,LineJoin=LineJoin.Round};
                g.DrawPath(p,path);
            }else if(cmd.c.Contains('/')) {
                var parts=cmd.c.Split('/');
                var box=path.GetBounds();box.Inflate(.25f,.25f);
                using var b=new LinearGradientBrush(box,Ink(parts[0]),Ink(parts[1]),LinearGradientMode.Vertical);
                g.FillPath(b,path);
            }else{
                using var b=new SolidBrush(Ink(cmd.c));
                g.FillPath(b,path);
            }
        }
        g.Restore(state);
    }
    public static Bitmap Background() {
        var art=new Bitmap(1408,1156,PixelFormat.Format32bppPArgb);
        using var g=Graphics.FromImage(art);
        Configure(g,2,2);
        Draw(g,"macBackdrop",0,0);
        return art;
    }
    public static GraphicsPath Pill(float x,float y,float w,float h,float r) {
        r=Math.Min(r,Math.Min(h,w)*.5f);
        var p=new GraphicsPath();
        p.AddArc(x,y,2*r,2*r,180,90);p.AddArc(x+w-2*r,y,2*r,2*r,270,90);
        p.AddArc(x+w-2*r,y+h-2*r,2*r,2*r,0,90);p.AddArc(x,y+h-2*r,2*r,2*r,90,90);
        p.CloseFigure();return p;
    }
    public static void Fill(Graphics g,string c,float x,float y,float w,float h,float r=50) {
        using var p=Pill(x,y,w,h,r);using var b=new SolidBrush(Ink(c));
        g.FillPath(b,p);
    }
    public static void Text(Graphics g,string caption,RectangleF area,float size,Color color,bool bold=true,bool center=false,bool wrap=false) {
        using var font=new Font("Microsoft YaHei UI",size,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel);
        using var format=new StringFormat {
            Alignment=center ? StringAlignment.Center : StringAlignment.Near,
            LineAlignment=StringAlignment.Center,
            FormatFlags=wrap ? StringFormatFlags.LineLimit : StringFormatFlags.NoWrap,
            Trimming=StringTrimming.EllipsisCharacter
        };
        using var brush=new SolidBrush(color);
        g.DrawString(caption,font,brush,area,format);
    }
}

// Owner drawing keeps Tab navigation, keyboard activation and screen-reader button roles.
internal sealed class IslandButton : Button {
    public enum Style { Pick, Clear, Check, Build, Link, Drop, Badge }
    public readonly Style Kind;
    private readonly string Glyph;
    private bool over,down;
    public IslandButton(Style kind,string title,string glyph="") {
        Kind=kind;Text=title;Glyph=glyph;
        SetStyle(ControlStyles.AllPaintingInWmPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.UserPaint|ControlStyles.SupportsTransparentBackColor,true);
        BackColor=Color.Transparent;FlatStyle=FlatStyle.Flat;FlatAppearance.BorderSize=0;
        UseVisualStyleBackColor=false;Cursor=Cursors.Hand;UseMnemonic=false;
        AccessibleRole=AccessibleRole.PushButton;
    }
    protected override void OnMouseEnter(EventArgs e){base.OnMouseEnter(e);over=true;Invalidate();}
    protected override void OnMouseLeave(EventArgs e){base.OnMouseLeave(e);over=false;down=false;Invalidate();}
    protected override void OnMouseDown(MouseEventArgs e){base.OnMouseDown(e);down=e.Button==MouseButtons.Left;Invalidate();}
    protected override void OnMouseUp(MouseEventArgs e){base.OnMouseUp(e);down=false;Invalidate();}
    protected override void OnKeyDown(KeyEventArgs e){base.OnKeyDown(e);if(e.KeyCode==Keys.Space){down=true;Invalidate();}}
    protected override void OnKeyUp(KeyEventArgs e){base.OnKeyUp(e);down=false;Invalidate();}
    protected override void OnEnabledChanged(EventArgs e){base.OnEnabledChanged(e);down=false;Invalidate();}
    protected override void OnPaint(PaintEventArgs e) {
        var g=e.Graphics;
        var parent=(Builder)Parent!;
        var scale=parent.ScaleFactor;
        float w=Width/scale,h=Height/scale;
        Island.Configure(g,scale,scale);
        bool hot=(over||Focused&&ShowFocusCues)&&Enabled;
        var color=Enabled?Island.Teal:Island.Muted;
        if(Kind==Style.Drop) {
            Island.Fill(g,hot||parent.Dragging?"f2faed":"fffdf4",2,2,w-4,h-4,24);
            using var border=Island.Pill(2,2,w-4,h-4,24);
            using var line=new Pen(hot||parent.Dragging?Island.Teal:Island.Ink("9ccbb2"),1.6f){DashPattern=[4,3]};
            g.DrawPath(line,border);
            Island.Draw(g,"folder",w/2-29,24);
            Island.Text(g,parent.Dragging?"松开即可导入文件夹":Text,new(22,80,w-44,32),19,Island.Cocoa,true,true);
            Island.Text(g,AccessibleDescription??"",new(16,110,w-32,26),14,Island.Muted,false,true);
        } else if(Kind==Style.Badge) {
            Island.Fill(g,hot?"fff4b3":"fff9e9",0,0,w,h);
            Island.Text(g,Text,new(0,0,w-16,h),11.5f,color,true,true);
            using var pen=new Pen(color,1.4f){StartCap=LineCap.Round,EndCap=LineCap.Round};
            g.DrawArc(pen,w-17,8,8,8,0,265);
            g.DrawLines(pen,new PointF[]{new(w-14,5),new(w-11,8),new(w-14,10)});
        } else {
            bool primary=Kind==Style.Build;
            float shadow=primary?4:Kind==Style.Link?0:2;
            if(Kind!=Style.Link){
                h-=shadow;
                Island.Fill(g,primary?"e4a949":"badbc6",0,shadow,w,h);
                if(down)g.TranslateTransform(0,shadow);
                Island.Fill(g,primary?hot?"ffe581":"ffda56":hot?"b9edd1":"d7f1df",0,0,w,h);
            } else if(hot)Island.Fill(g,"e4f3dd",0,0,w,h);
            float size=primary?18:Kind==Style.Clear?18:14;
            if(primary || Glyph=="journal" || Glyph=="repository")color=primary?Island.Cocoa:Island.Muted;
            if(Glyph.Length==0)Island.Text(g,Text,new(0,0,w,h),size,color,true,true);
            else {
                using var font=new Font("Microsoft YaHei UI",size,FontStyle.Bold,GraphicsUnit.Pixel);
                float icon=primary?30:22, gap=primary?10:6;
                float t=Math.Min(g.MeasureString(Text,font).Width+2,w-icon-gap-2);
                float x=(w-t-icon-gap)*.5f;
                var save=g.Save();
                g.TranslateTransform(x,(h-icon)/2);
                if(Glyph is "settings" or "tools" or "search" or "book")Symbol(g,Glyph,color);
                else Island.Draw(g,Glyph,0,0);
                g.Restore(save);
                Island.Text(g,Text,new(x+icon+gap,0,t,h),size,color,true,true);
            }
            if(!Enabled && Kind!=Style.Link)Island.Fill(g,"fff9e960",0,0,w,h);
        }
        if(Focused&&ShowFocusCues) {
            using var p=new Pen(Island.Teal,1.5f){DashStyle=DashStyle.Dot};
            using var outline=Island.Pill(4,4,w-8,h-8,22);g.DrawPath(p,outline);
        }
    }
    private static void Symbol(Graphics g,string name,Color color) {
        using var pen=new Pen(color,1.7f){StartCap=LineCap.Round,EndCap=LineCap.Round};
        if(name=="book"){
            g.TranslateTransform(10.5f,11);g.RotateTransform(-9);g.TranslateTransform(-10.5f,-11);
            Island.Fill(g,"176451",3,2,16,19,3);
            Island.Fill(g,"fff0bd",4,3,14,16,2);
            Island.Fill(g,"299c7e",3,1,16,16,3);
            Island.Fill(g,"18765f",5,1.5f,1.5f,15,1);
            Island.Fill(g,"fff9da",7.6f,4.1f,9.5f,9.5f,5);
            Island.Fill(g,"ffc449",14,16.5f,2.7f,5,0.5f);
            g.TranslateTransform(8,4.7f);g.ScaleTransform(.27f,.27f);
            Island.Draw(g,"signature",0,0);
        }else if(name=="search"){
            g.DrawEllipse(pen,3,3,11,11);g.DrawLine(pen,13,13,18,18);
        }else if(name=="settings"){
            for(int i=0;i<3;i++){
                int x=i==1?12:6,y=5+i*6;
                g.DrawLine(pen,3,y,x-2,y);g.DrawLine(pen,x+2,y,19,y);
                g.DrawEllipse(pen,x-2,y-1.8f,4,3.6f);
            }
        }else{
            g.DrawArc(pen,11,2,9,9,-5,273);
            g.DrawLines(pen,new PointF[]{new(15,2),new(14,6),new(16,8),new(20,6)});
            g.DrawLine(pen,12,9,4,17);g.DrawEllipse(pen,2,16,4,4);
            g.DrawLine(pen,4,3,9,8);g.DrawLine(pen,13,13,18,18);g.DrawLine(pen,14,12,19,17);
        }
    }
}
