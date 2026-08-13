{ pkgs, ... }:

{
  services.printing = {
    enable = true;

    # Anything built in the last decade speaks driverless IPP (AirPrint /
    # IPP Everywhere) and needs nothing here. Gutenprint covers the older
    # PostScript-less models; per-vendor drivers (hplip, brlaser, splix,
    # cups-brother-*) go in this list if a specific printer needs one.
    drivers = with pkgs; [ gutenprint ];

    # Follows services.avahi.enable, so it needs turning off by hand. Left on it
    # would silently add a queue for anything advertising itself on whatever
    # network this laptop joins — hotel, café, conference wifi. Redundant now
    # that avahi's firewall hole is shut (below), but it stays explicit so that
    # reopening that port does not quietly bring auto-queueing back with it.
    browsed.enable = false;
  };

  # Network printers announce themselves over mDNS, so without a responder they
  # stay invisible and <printer>.local never resolves.
  services.avahi = {
    enable = true;
    nssmdns4 = true;

    # Defaults to true, which punches 5353/udp open on every network this laptop
    # joins. mDNS replies arrive as multicast from the printer's own address, so
    # conntrack never matches them as ESTABLISHED — closing the port therefore
    # does stop discovery working, not just the advertising half. That is the
    # accepted trade here: a roaming laptop exposes nothing by default, and a
    # printer gets pinned by address instead (see ensurePrinters below). Flip
    # this to true while on a network you trust if you want the Add Printer
    # dialog to populate itself again.
    openFirewall = false;
  };

  # COSMIC has no printer panel yet, so without this the only UI is the CUPS
  # web interface on localhost:631. Members of wheel can administer printers
  # without a password — the cups module ships that polkit rule itself.
  environment.systemPackages = [ pkgs.system-config-printer ];

  # With mDNS discovery closed off, this is the supported way to get a network
  # printer: pin it declaratively by address rather than waiting for it to
  # announce itself. USB printers are unaffected and still just work.
  #
  # hardware.printers.ensurePrinters = [{
  #   name = "office";
  #   deviceUri = "ipp://192.0.2.10/ipp/print";
  #   model = "everywhere";          # driverless IPP; no driver package needed
  # }];
}
