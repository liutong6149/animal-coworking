# 把文件变成图片。只用 Windows 自带的功能，不弹窗。最后一行输出总页数。
#   PDF：从第 From 页（0 起）起转 Count 页，存成 <Out>-p0.png、<Out>-p1.png……
#   其他（视频、Office、动图）：取资源管理器里看到的那种缩略图，存成 <Out>-p0.png
param([string]$File, [string]$Out, [int]$From = 0, [int]$Count = 4, [int]$Width = 1400)
$ErrorActionPreference = 'Stop'
if ([IO.Path]::GetExtension($File) -eq '.pdf') {
	Add-Type -AssemblyName System.Runtime.WindowsRuntime
	$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
	$null = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
	$null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
	$all = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
	$withResult = @($all | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
	$noResult = @($all | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' })[0]
	function Wait-Result($op, $type) { $t = $withResult.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(); $t.Result }
	$doc = Wait-Result ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync((Wait-Result ([Windows.Storage.StorageFile]::GetFileFromPathAsync($File)) ([Windows.Storage.StorageFile])))) ([Windows.Data.Pdf.PdfDocument])
	for ($i = $From; $i -lt [Math]::Min($From + $Count, $doc.PageCount); $i++) {
		$page = $doc.GetPage($i)
		$o = New-Object Windows.Data.Pdf.PdfPageRenderOptions
		$o.DestinationWidth = $Width
		$s = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
		$noResult.Invoke($null, @($page.RenderToStreamAsync($s, $o))).Wait()
		$f = [IO.File]::Create("$Out-p$i.png")
		[System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($s.GetInputStreamAt(0)).CopyTo($f)
		$f.Close(); $s.Dispose(); $page.Dispose()
	}
	$doc.PageCount
}
else {
	Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Runtime.InteropServices;
public static class Thumb {
	[StructLayout(LayoutKind.Sequential)] struct SIZE { public int w, h; }
	[ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IFactory { [PreserveSig] int GetImage(SIZE size, int flags, out IntPtr bmp); }
	[DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)] static extern void SHCreateItemFromParsingName(string path, IntPtr ctx, [MarshalAs(UnmanagedType.LPStruct)] Guid iid, [MarshalAs(UnmanagedType.Interface)] out IFactory item);
	[DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
	public static bool Save(string file, string png, int px) {
		IFactory f; SHCreateItemFromParsingName(file, IntPtr.Zero, typeof(IFactory).GUID, out f);
		SIZE s; s.w = px; s.h = px; IntPtr h;
		if (f.GetImage(s, 0x8 | 0x1, out h) != 0) return false;      // 只要真正的缩略图，不要文件图标
		using (Image i = Image.FromHbitmap(h)) i.Save(png, System.Drawing.Imaging.ImageFormat.Png);
		DeleteObject(h); return true;
	}
}
'@
	if ([Thumb]::Save($File, "$Out-p0.png", 1024)) { 1 } else { 0 }
}
