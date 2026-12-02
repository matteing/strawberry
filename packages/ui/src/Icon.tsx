import scope from "./assets/scope.svg";
import block from "./assets/block.svg";
import tram from "./assets/tram.svg";
import record from "./assets/record.svg";
import wand from "./assets/wand.svg";
import berry from "./assets/berry.svg";
import key from "./assets/key.svg";
import keyring from "./assets/keyring.svg";
import mail from "./assets/mail.svg";
import kit from "./assets/kit.svg";

const images = { berry, key, keyring, mail, kit, wand, record, tram, block, scope };
export type IconName = keyof typeof images;

export function Icon({ name }: { name: IconName }) {
  return <img className="jam-icon" src={images[name]} alt="" draggable={false} />;
}
