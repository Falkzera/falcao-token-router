#!/usr/bin/perl
# Carrega o adaptador dentro do perl (binário da plataforma) e chama np_run.
use strict;
use warnings;
use DynaLoader;
my $lib = shift or die "uso: now-playing.pl <adapter.dylib>\n";
my $h = DynaLoader::dl_load_file($lib, 0) or die DynaLoader::dl_error();
my $sym = DynaLoader::dl_find_symbol($h, "np_run") or die DynaLoader::dl_error();
DynaLoader::dl_install_xsub("main::np_run", $sym);
np_run();
