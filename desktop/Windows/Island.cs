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
        foreach (string key in new[]{"backdrop","folder","key","parcel","shoot","glass","plane","chevron","warning","ok","note"})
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
        Draw(g,"backdrop",0,0);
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
    public enum Style { Pick, Clear, Check, Build }
    public readonly Style Kind;
    private readonly string Glyph;
    private bool over,down;
    public IslandButton(Style kind,string title,string glyph="") {
        Kind=kind;Text=title;Glyph=glyph;
        SetStyle(ControlStyles.AllPaintingInWmPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.UserPaint,true);
        BackColor=Island.Cream;FlatStyle=FlatStyle.Flat;FlatAppearance.BorderSize=0;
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
        var big=Kind==Style.Build || Kind==Style.Check;
        float dy=big?4:2;
        g.Clear(BackColor);
        Island.Configure(g,scale,scale);
        bool highlight=(over||Focused&&ShowFocusCues)&&Enabled;
        var (baseColor,edge,bright)=Kind switch {
            Style.Build=>("ffda56","e4a949","ffe581"),
            Style.Check=>("d2f2e1","acd9bd","b9edd1"),
            Style.Clear=>("f4eccf","e2d7b9","fff2b8"),
            _=>("d7f1df","b9e1c8","bcebd3")
        };
        h-=dy;
        Island.Fill(g,edge,0,dy,w,h);
        if(down)g.TranslateTransform(0,dy);
        Island.Fill(g,highlight?bright:baseColor,0,0,w,h);
        if(Kind==Style.Pick) {
            Island.Text(g,Text,new(0,0,w-15,h),15,Island.Teal,true,true);
            Island.Draw(g,"chevron",w*.5f+16,h*.5f-6);
        } else if(Kind==Style.Clear) {
            using var p=new Pen(Island.Muted,2.2f){StartCap=LineCap.Round,EndCap=LineCap.Round};
            float x=w/2,y=h/2;
            g.DrawLine(p,x-4,y-4,x+4,y+4);g.DrawLine(p,x-4,y+4,x+4,y-4);
        } else {
            int size=Kind==Style.Build?19:16;
            using var f=new Font("Microsoft YaHei UI",size,FontStyle.Bold,GraphicsUnit.Pixel);
            float t=Math.Min(g.MeasureString(Text,f).Width+3,w-44);
            float x=(w-t-36)*.5f;
            float iconSize=Glyph=="plane"?30:Glyph=="glass"?28:26;
            Island.Draw(g,Glyph,x,(h-iconSize)*.5f);
            Island.Text(g,Text,new(x+36,0,t,h),size, Kind==Style.Build?Island.Cocoa:Island.Teal,true,true);
        }
        if(!Enabled)Island.Fill(g,"fff9e960",0,0,w,h);
        if(Focused&&ShowFocusCues) {
            using var p=new Pen(Island.Teal,1.8f){DashStyle=DashStyle.Dot};
            using var outline=Island.Pill(3,3,w-6,h-6,30);g.DrawPath(p,outline);
        }
    }
}
