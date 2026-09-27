param([Parameter(Mandatory)][int]$BrowserProcessId)
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'patch.ps1') -SkipMain
Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;
[StructLayout(LayoutKind.Sequential)] public struct TaskbarReadKey { public Guid Format; public uint Id; }
[StructLayout(LayoutKind.Explicit, Size=24)] public struct TaskbarReadValue {
    [FieldOffset(0)] public ushort Type;
    [FieldOffset(8)] public IntPtr Value;
}
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface TaskbarReadStore {
    [PreserveSig] int GetCount(out uint count);
    [PreserveSig] int GetAt(uint index, out TaskbarReadKey key);
    [PreserveSig] int GetValue(ref TaskbarReadKey key, out TaskbarReadValue value);
}
public static class TaskbarReadProperties {
    [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid iid, out TaskbarReadStore store);
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref TaskbarReadValue value);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hwnd, uint command);
    public static Dictionary<string,string> Read(IntPtr hwnd) {
        var iid = typeof(TaskbarReadStore).GUID;
        TaskbarReadStore store;
        Marshal.ThrowExceptionForHR(SHGetPropertyStoreForWindow(hwnd, ref iid, out store));
        var result = new Dictionary<string,string>();
        try {
            uint count; Marshal.ThrowExceptionForHR(store.GetCount(out count));
            for(uint i=0; i<count; i++) {
                TaskbarReadKey key; Marshal.ThrowExceptionForHR(store.GetAt(i,out key));
                TaskbarReadValue value; Marshal.ThrowExceptionForHR(store.GetValue(ref key,out value));
                try { result[key.Format.ToString()+":"+key.Id] = value.Type==31 ? Marshal.PtrToStringUni(value.Value) : "VT="+value.Type+" value="+value.Value; }
                finally { PropVariantClear(ref value); }
            }
        } finally { Marshal.ReleaseComObject(store); }
        return result;
    }
}
'@
foreach ($handle in @(Get-CodexTopLevelWindowHandles -ProcessId $BrowserProcessId)) {
    $title = Get-CodexNativeWindowTitle -WindowHandle $handle
    if (-not $title) { continue }
    try { $properties = [TaskbarReadProperties]::Read($handle) }
    catch { $properties = @{ read_error=$_.Exception.Message } }
    [ordered]@{
        hwnd=[int64]$handle; title=$title
        visible=[TaskbarReadProperties]::IsWindowVisible($handle)
        owner=[int64][TaskbarReadProperties]::GetWindow($handle,4)
        properties=$properties
    } | ConvertTo-Json -Depth 5 -Compress
}
