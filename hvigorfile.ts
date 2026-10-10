import { hvigor } from '@ohos/hvigor';
import { appTasks, OhosAppContext, OhosPluginId } from '@ohos/hvigor-ohos-plugin';
import { existsSync, readFileSync } from 'fs';
import { join } from 'path';

// Machine-local signing configuration stays outside the tracked build profile.
hvigor.afterNodeEvaluate(node => {
    const root = hvigor.getRootNode();
    if (node !== root) {
        return;
    }
    const localConfig = join(root.getNodePath(), '.signing.local.json');
    if (!existsSync(localConfig)) {
        return;
    }
    const context = root.getContext(OhosPluginId.OHOS_APP_PLUGIN) as OhosAppContext;
    const signing = JSON.parse(readFileSync(localConfig, 'utf8'));
    const profile = context.getBuildProfileOpt();
    const name = signing.buildModes[context.getBuildMode()];
    if (!name || !signing.signingConfigs.some(config => config.name === name)) {
        throw new Error('Local signing configuration is missing the selected build mode.');
    }
    profile.app.signingConfigs = signing.signingConfigs;
    profile.app.products.forEach(product => {
        product.signingConfig = name;
    });
    context.setBuildProfileOpt(profile);
});

export default {
  system: appTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []       /* Custom plugin to extend the functionality of Hvigor. */
}