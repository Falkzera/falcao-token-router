// Adaptador de "Now Playing". Desde o macOS 15.4 o MediaRemote só responde a
// binários da plataforma: carregado dentro do /usr/bin/perl ele continua respondendo.
// Uma chamada = uma linha JSON no stdout (ou "null"). Comando opcional via NP_COMMAND.
#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*GetInfo)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetPlaying)(dispatch_queue_t, void (^)(BOOL));
typedef BOOL (*SendCommand)(int, NSDictionary *);

static NSString *const P = @"kMRMediaRemoteNowPlayingInfo";

void np_run(void) {
    void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (!mr) { puts("null"); return; }

    const char *cmd = getenv("NP_COMMAND");  // 0 play, 1 pause, 2 alterna, 4 próxima, 5 anterior
    if (cmd) {
        SendCommand send = (SendCommand)dlsym(mr, "MRMediaRemoteSendCommand");
        if (send) send(atoi(cmd), nil);
        // O envio é assíncrono (XPC): saindo na hora, o processo morre antes de
        // a mensagem partir e o comando some sem erro. Medido: sem esta espera,
        // play/pausa não fazia nada.
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
        puts("{}");
        return;
    }

    GetInfo getInfo = (GetInfo)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo");
    GetPlaying getPlaying = (GetPlaying)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    if (!getInfo || !getPlaying) { puts("null"); return; }

    dispatch_queue_t q = dispatch_get_global_queue(0, 0);
    dispatch_group_t g = dispatch_group_create();
    __block NSDictionary *info = nil;
    __block BOOL playing = NO;
    dispatch_group_enter(g);
    getInfo(q, ^(NSDictionary *d) { info = d; dispatch_group_leave(g); });
    dispatch_group_enter(g);
    getPlaying(q, ^(BOOL p) { playing = p; dispatch_group_leave(g); });
    dispatch_group_wait(g, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));

    NSString *title = info[[P stringByAppendingString:@"Title"]];
    if (!title.length) { puts("null"); return; }

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"title"] = title;
    out[@"playing"] = @(playing);
    for (NSString *k in @[@"Artist", @"Album", @"Duration", @"ElapsedTime", @"PlaybackRate"]) {
        id v = info[[P stringByAppendingString:k]];
        if (v) out[[k lowercaseString]] = v;
    }
    NSDate *ts = info[[P stringByAppendingString:@"Timestamp"]];
    if (ts) out[@"timestamp"] = @(ts.timeIntervalSince1970);
    NSData *art = info[[P stringByAppendingString:@"ArtworkData"]];
    // capa só quando pedida: o app pede de novo apenas quando a música muda
    if (art && getenv("NP_ARTWORK")) out[@"artwork"] = [art base64EncodedStringWithOptions:0];

    NSData *json = [NSJSONSerialization dataWithJSONObject:out options:0 error:nil];
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
}
