//
// Copyright (C) 2011-2012 Robert Dyer, Rico Tzschichholz
//
// This file is part of Plank.
//
// Plank is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Plank is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

namespace Plank {
  /**
   * A dock item for applications which aren't pinned or doesn't have a matched desktop-files.
   *
   * Usually this represents a running application while it is possible it is a virtual item
   * added through e.g. libunity-support to show specific application information.
   */
  public class TransientDockItem : ApplicationDockItem {
    const uint ICON_UPDATE_DELAY = 200U;

    uint delayed_update_timer_id = 0U;
    // the icon of a Mac application comes from org.mintmacos.AppsMac1 (the .icns PNGs), not from the window (_NET_WM_ICON is only 64 and 128 px)
    bool mac_icon_loaded = false;

    internal TransientDockItem.with_application (Bamf.Application app)
    {
      GLib.Object (Prefs: new DockItemPreferences (), App: app);
    }

    public TransientDockItem.with_launcher (string launcher_uri)
    {
      GLib.Object (Prefs: new DockItemPreferences.with_launcher (launcher_uri), App: null);
    }

    construct
    {
      if (App != null) {
        var launcher = Matcher.desktop_file_for_application (App);
        if (launcher == null) {
          // a Mac application in Darling has no .desktop: its windows name it (_DARLING_APP_NAME) and give the icon (_NET_WM_ICON)
          Text = WindowControl.get_darling_app_name (App) ?? App.get_name ();
          update_forced_pixbuf ();
          var klass = WindowControl.get_darling_class (App);
          if (klass != null)
            load_mac_icon.begin (klass);
        } else {
          Prefs.Launcher = launcher;
          load_from_launcher ();
        }
      } else if (Prefs.Launcher != "") {
        load_from_launcher ();
      } else {
        critical ("No source of information for this item available");
      }
    }

    ~TransientDockItem () {
      if (delayed_update_timer_id > 0U) {
        Source.remove (delayed_update_timer_id);
        delayed_update_timer_id = 0U;
      }
    }

    /**
     * Asks org.mintmacos.AppsMac1.Resolver for the .app of a window class and takes its PNG nearest to (and not below) 256 px.
     * The service makes the PNGs apart: while "iconos" comes empty it asks again, up to 6 times, one second apart.
     */
    async void load_mac_icon (string klass) {
      for (var tries = 0; tries < 6; tries++) {
        try {
          var bus = yield Bus.get (BusType.SESSION);
          var reply = yield bus.call ("org.mintmacos.AppsMac1", "/org/mintmacos/AppsMac1", "org.mintmacos.AppsMac1", "Resolver",
                                      new Variant ("(s)", klass), new VariantType ("(a{sv})"), DBusCallFlags.NONE, 5000);
          var icons = reply.get_child_value (0).lookup_value ("iconos", null);
          string? best = null;
          uint best_px = 0U;
          for (size_t i = 0; icons != null && i < icons.n_children (); i++) {
            var pair = icons.get_child_value (i);
            var px = pair.get_child_value (0).get_uint32 ();
            var good = best == null || (px >= 256U && (best_px < 256U || px < best_px)) || (best_px < 256U && px > best_px);
            if (good) {
              best = pair.get_child_value (1).get_string ();
              best_px = px;
            }
          }
          if (best != null) {
            ForcePixbuf = new Gdk.Pixbuf.from_file (best);
            mac_icon_loaded = true;
            return;
          }
        } catch (Error e) {
          return;
        }

        Timeout.add_seconds (1U, load_mac_icon.callback);
        yield;
      }
    }

    void update_forced_pixbuf () {
      if (delayed_update_timer_id > 0U || mac_icon_loaded)
        return;

      ForcePixbuf = WindowControl.get_app_icon (App);
      if (ForcePixbuf != null)
        return;

      // if there is no window-icon available yet then schedule a 2nd try
      delayed_update_timer_id = Gdk.threads_add_timeout (ICON_UPDATE_DELAY, () => {
        delayed_update_timer_id = 0U;

        if (App != null && !mac_icon_loaded)
          ForcePixbuf = WindowControl.get_app_icon (App);

        return false;
      });
    }

    /**
     * {@inheritDoc}
     */
    public override bool can_be_removed () {
      return false;
    }

    /**
     * {@inheritDoc}
     */
    public override bool is_valid () {
      return true;
    }
  }
}
