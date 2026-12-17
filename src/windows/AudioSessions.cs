using System;
using System.Runtime.InteropServices;

namespace Interlude
{
    internal static class AudioSessions
    {
        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class DeviceEnumerator { }

        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IDevices
        {
            void EnumAudioEndpoints(int flow, uint mask, out IEndpoints endpoints);
        }

        [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IEndpoints
        {
            void GetCount(out uint count);
            void Item(uint index, out IDevice endpoint);
        }

        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IDevice
        {
            void Activate(ref Guid iid, uint context, IntPtr parameters, out IManager manager);
        }

        [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IManager
        {
            void GetAudioSessionControl();
            void GetSimpleAudioVolume();
            void GetSessionEnumerator(out ISessions sessions);
        }

        [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface ISessions
        {
            void GetCount(out int count);
            void GetSession(int index, [MarshalAs(UnmanagedType.IUnknown)] out object session);
        }

        [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface ISession
        {
            void GetState(out int state);
            void GetDisplayName();
            void SetDisplayName();
            void GetIconPath();
            void SetIconPath();
            void GetGroupingParam();
            void SetGroupingParam();
            void RegisterAudioSessionNotification();
            void UnregisterAudioSessionNotification();
            void GetSessionIdentifier();
            void GetSessionInstanceIdentifier();
            void GetProcessId(out int processId);
        }

        private static void Read(IDevice device, Action<int> active)
        {
            var iid = typeof(IManager).GUID;
            IManager manager = null;
            ISessions sessions = null;
            try
            {
                device.Activate(ref iid, 23, IntPtr.Zero, out manager);
                manager.GetSessionEnumerator(out sessions);
                sessions.GetCount(out int count);
                for (int index = 0; index < count; index++)
                {
                    sessions.GetSession(index, out object entry);
                    try
                    {
                        var session = entry as ISession;
                        if (session == null) continue;
                        session.GetState(out int state);
                        if (state != 1) continue;
                        session.GetProcessId(out int processId);
                        if (processId > 0) active(processId);
                    }
                    finally { if (entry != null) Marshal.ReleaseComObject(entry); }
                }
            }
            finally
            {
                if (sessions != null) Marshal.ReleaseComObject(sessions);
                if (manager != null) Marshal.ReleaseComObject(manager);
            }
        }

        public static void Visit(bool input, Action<int> active)
        {
            IDevices devices = null;
            IEndpoints endpoints = null;
            try
            {
                devices = (IDevices)new DeviceEnumerator();
                devices.EnumAudioEndpoints(input ? 1 : 0, 1, out endpoints);
                endpoints.GetCount(out uint count);
                for (uint index = 0; index < count; index++)
                {
                    endpoints.Item(index, out IDevice device);
                    try { Read(device, active); }
                    catch (Exception error) when (error is COMException || error is UnauthorizedAccessException) { }
                    finally { Marshal.ReleaseComObject(device); }
                }
            }
            catch (Exception error) when (error is COMException || error is UnauthorizedAccessException) { }
            finally
            {
                if (endpoints != null) Marshal.ReleaseComObject(endpoints);
                if (devices != null) Marshal.ReleaseComObject(devices);
            }
        }
    }
}
